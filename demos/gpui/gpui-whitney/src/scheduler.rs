//! Where a GPUI dispatcher's jobs run: the main thread's queue, which wakes its `poll`, a few
//! workers for the background's, and one thread for those that wait.

use std::cmp::Ordering;
use std::collections::{BinaryHeap, VecDeque};
use std::io;
use std::os::fd::RawFd;
use std::sync::{Arc, Condvar, Mutex, MutexGuard, PoisonError};
use std::thread;
use std::time::{Duration, Instant};

/// A job: GPUI's runnable, whatever its version calls it.
pub trait Job: Send + 'static {
    fn run(self);
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

struct Timed<J> {
    at: Instant,
    order: u64,
    job: J,
}

impl<J> Ord for Timed<J> {
    // The heap's greatest is the soonest.
    fn cmp(&self, other: &Self) -> Ordering {
        (other.at, other.order).cmp(&(self.at, self.order))
    }
}

impl<J> PartialOrd for Timed<J> {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

impl<J> PartialEq for Timed<J> {
    fn eq(&self, other: &Self) -> bool {
        self.cmp(other).is_eq()
    }
}

impl<J> Eq for Timed<J> {}

struct Queues<J> {
    background: Mutex<VecDeque<J>>,
    background_came: Condvar,
    timed: Mutex<(BinaryHeap<Timed<J>>, u64)>,
    timed_came: Condvar,
    main: Mutex<VecDeque<J>>,
    /// A pipe whose reading end is ready while the main queue has something new.
    wake: [RawFd; 2],
}

pub struct Scheduler<J> {
    queues: Arc<Queues<J>>,
    main_thread: thread::ThreadId,
}

impl<J: Job> Scheduler<J> {
    /// The calling thread is the main one.
    pub fn new() -> io::Result<Self> {
        let mut wake = [0; 2];
        // SAFETY: two descriptors are written; both stay open as long as the process.
        if unsafe { libc::pipe(wake.as_mut_ptr()) } != 0 {
            return Err(io::Error::last_os_error());
        }
        for end in wake {
            unsafe {
                libc::fcntl(end, libc::F_SETFL, libc::fcntl(end, libc::F_GETFL) | libc::O_NONBLOCK);
                libc::fcntl(end, libc::F_SETFD, libc::FD_CLOEXEC);
            }
        }
        let queues = Arc::new(Queues::<J> {
            background: Mutex::default(),
            background_came: Condvar::new(),
            timed: Mutex::new((BinaryHeap::new(), 0)),
            timed_came: Condvar::new(),
            main: Mutex::default(),
            wake,
        });
        // A job may wait for a program: more than one, on a machine that says it has one.
        let workers = thread::available_parallelism().map_or(1, usize::from).clamp(3, 6);
        for worker in 0..workers {
            let queues = queues.clone();
            thread::Builder::new().name(format!("gpui-worker-{worker}")).spawn(move || loop {
                let mut jobs = lock(&queues.background);
                let job = loop {
                    match jobs.pop_front() {
                        Some(job) => break job,
                        None => jobs = queues.background_came.wait(jobs).unwrap_or_else(PoisonError::into_inner),
                    }
                };
                drop(jobs);
                job.run();
            })?;
        }
        let timers = queues.clone();
        thread::Builder::new().name("gpui-timers".into()).spawn(move || {
            let mut timed = lock(&timers.timed);
            loop {
                let now = Instant::now();
                match timed.0.peek().map(|next| next.at.saturating_duration_since(now)) {
                    None => timed = timers.timed_came.wait(timed).unwrap_or_else(PoisonError::into_inner),
                    Some(Duration::ZERO) => {
                        let due = timed.0.pop();
                        drop(timed);
                        if let Some(due) = due {
                            due.job.run();
                        }
                        timed = lock(&timers.timed);
                    }
                    Some(left) => {
                        timed = timers.timed_came.wait_timeout(timed, left).unwrap_or_else(PoisonError::into_inner).0;
                    }
                }
            }
        })?;
        Ok(Self { queues, main_thread: thread::current().id() })
    }

    pub fn is_main_thread(&self) -> bool {
        thread::current().id() == self.main_thread
    }

    pub fn background(&self, job: J) {
        lock(&self.queues.background).push_back(job);
        self.queues.background_came.notify_one();
    }

    pub fn after(&self, wait: Duration, job: J) {
        let mut timed = lock(&self.queues.timed);
        timed.1 += 1;
        let order = timed.1;
        timed.0.push(Timed { at: Instant::now() + wait, order, job });
        self.queues.timed_came.notify_one();
    }

    pub fn main(&self, job: J) {
        let mut jobs = lock(&self.queues.main);
        jobs.push_back(job);
        // Full, it is ready already.
        unsafe { libc::write(self.queues.wake[1], [1u8].as_ptr().cast(), 1) };
    }

    /// Runs the main thread's jobs that came before the call, and no more: those they queue wait for
    /// the next, so that events and frames come between. How many it ran.
    pub fn run_main(&self) -> usize {
        debug_assert!(self.is_main_thread());
        let mut bytes = [0u8; 256];
        while unsafe { libc::read(self.queues.wake[0], bytes.as_mut_ptr().cast(), bytes.len()) } == bytes.len() as isize {}
        let count = lock(&self.queues.main).len();
        for ran in 0..count {
            let Some(job) = lock(&self.queues.main).pop_front() else { return ran };
            job.run();
        }
        count
    }

    /// Waits until a job came for the main thread, one of the descriptors is ready, or the time is up.
    pub fn wait(&self, descriptors: &[RawFd], timeout: Option<Duration>) {
        if !lock(&self.queues.main).is_empty() {
            return;
        }
        let mut polled: Vec<libc::pollfd> = std::iter::once(&self.queues.wake[0])
            .chain(descriptors)
            .map(|&fd| libc::pollfd { fd, events: libc::POLLIN, revents: 0 })
            .collect();
        // Rounded up: a wait cut short would spin until its time.
        let milliseconds = timeout.map_or(-1, |timeout| timeout.as_micros().div_ceil(1000).min(1 << 30) as i32);
        // SAFETY: the list is as long as said.
        unsafe { libc::poll(polled.as_mut_ptr(), polled.len() as libc::nfds_t, milliseconds) };
    }
}
