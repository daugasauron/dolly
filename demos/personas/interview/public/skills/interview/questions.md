# The question chains

Each chain: its id, the opening question, the points a senior's answer covers, follow-ups for a
vague, wrong or partial answer, and deeper questions after a good one. The points are what to
listen for, not a script: a strong candidate gets there in their own order and words.

## virtual-memory

**Ask:** What is virtual memory?

Points:
- Each process sees its own address space; the MMU translates virtual pages to physical frames
  through per-process page tables (4 KiB pages; huge pages of 2 MiB and 1 GiB).
- Isolation and protection: per-page permissions (read, write, execute), the kernel's half
  out of reach, one process cannot address another's memory.
- Pages are mapped lazily: a page fault on first touch. Minor faults map a page already in
  memory (zeroed, page cache, copy-on-write); major faults wait for the disk.
- More than RAM: swap, file-backed mappings (mmap, shared libraries mapped once), copy-on-write
  after fork.
- The cost: the TLB caches translations; a miss walks the page tables; huge pages relieve it;
  a context switch flushes or tags it (PCID, ASID).
- Overcommit: Linux grants allocations beyond RAM and swap; the failure comes later, at a page
  fault, and the OOM killer picks a victim (oom_score). In a container, the cgroup's limit
  counts resident memory and page cache, not virtual size.

Follow-ups:
- Two processes print the same pointer value. Do they point at the same memory?
- What happens on the very first write to a page malloc just returned?
- malloc(8 GB) succeeds on a machine with 4 GB free. How, and what happens next?
- Is virtual memory just swap?

Deeper:
- A service's p99 latency jumps when a batch job runs beside it, and CPU is not saturated. How
  could memory be the cause? (major faults, swap, page cache evicted, compaction stalls)
- A container is OOM-killed while its runtime reports plenty of free heap. Explain.
- What does fork() cost a process with 50 GB resident, and when is the cost paid? (Redis's
  background save)
- Why would one database ask you to disable transparent huge pages, and another to reserve huge
  pages explicitly?

## http

**Ask:** What's the difference between HTTP/1.1 and HTTP/2?

Points:
- The same semantics (methods, headers, status codes); a different framing: text in HTTP/1.1,
  binary frames in HTTP/2.
- HTTP/1.1 carries one request at a time per connection (pipelining is unused in practice), so
  browsers open about six connections per host; hence domain sharding, sprites and bundling.
- HTTP/2 multiplexes many streams over one connection, with flow control per stream; priorities
  existed, are little used, and were simplified.
- Header compression (HPACK): repeated headers such as cookies cost little.
- Server push was specified and is gone in practice.
- Head-of-line blocking moves from HTTP to TCP: one lost packet stalls every stream. HTTP/3 runs
  over QUIC (UDP) with loss recovery per stream, TLS 1.3 built in, 0-RTT and 1-RTT handshakes,
  and connections that survive a change of address.
- Proxies and load balancers: HTTP/2 is hop by hop; an L7 balancer may speak HTTP/1.1 to the
  backends; an L4 balancer spreads long-lived HTTP/2 connections, not requests.

Follow-ups:
- A page loads 80 small images over HTTP/1.1. What limits how fast they arrive?
- What does multiplexing buy over opening more connections?
- What does a request look like on the wire in each?

Deeper:
- On a lossy mobile network, HTTP/2 can be slower than HTTP/1.1 with six connections. Why?
- Why did HTTP/3 move to UDP rather than fix TCP? (middleboxes, kernel stacks, deployment)
- A gRPC service sits behind an L4 load balancer, and after a deploy one backend takes most of
  the traffic. Why, and what do you change?
- What can go wrong when a proxy turns HTTP/2 into HTTP/1.1 for the backend? (request
  smuggling, header handling, lost per-stream flow control)

## concurrency

**Ask:** Two threads each increment a shared counter a million times. What can the final value
be, and how do you make it right?

Points:
- `count += 1` is a read, an add and a write: interleaved, updates are lost; any value up to two
  million, in theory as low as two.
- Fixes: a mutex; an atomic increment (fetch-and-add, compare-and-swap); or a counter per
  thread summed at the end, with no sharing at all.
- The costs: contention, a cache line bouncing between cores; false sharing when per-thread
  counters share a line.
- Visibility and ordering: without synchronization a write may not be seen, or seen out of
  order; the memory model's happens-before; volatile is not atomic.
- In Python, the GIL does not make `+=` atomic; free-threaded builds make it matter more.
- Deadlock: two locks taken in different orders; a global lock order, or timeouts.

Follow-ups:
- Walk me through what `count += 1` does, step by step.
- Each thread finishes its loop. Why isn't the result always two million?
- What does a mutex guarantee besides mutual exclusion?

Deeper:
- The atomic counter is now the bottleneck on 64 cores. What do you do?
- A service hangs about once a week, two locks, two code paths. How do you find it, and how do
  you prevent it?
- When would you choose a lock-free queue over a mutex, and what does it cost you?
- async/await or threads for an I/O-bound service: where does each break down?

## databases

**Ask:** How does an index make a query faster, and what does it cost?

Points:
- A B-tree: ordered, a lookup in O(log n) and range scans in order; without an index, a full
  scan.
- Composite indexes: the leftmost prefix; equality columns before range columns; a covering
  index answers from the index alone.
- The costs: every write updates every index; storage; memory for the hot part; too many
  indexes slow writes.
- The planner: selectivity and statistics; it may rightly ignore an index for a predicate that
  matches much of the table; stale statistics give bad plans; EXPLAIN ANALYZE.
- A function or an implicit cast on the column defeats the index; an expression index fixes it.
- Isolation levels: read committed allows lost updates and non-repeatable reads; snapshot or
  repeatable read still allows write skew; serializable prevents it, with aborts to retry.

Follow-ups:
- What does the database do for `WHERE email = ?` without an index?
- An index on (last_name, first_name): does `WHERE first_name = 'Ann'` use it?
- What is a dirty read, and which level allows one?

Deeper:
- Two requests each read a balance of 100 and each withdraw 80. Which isolation level prevents
  the overdraft, and what does it cost? What else would you do? (`SELECT ... FOR UPDATE`, a
  conditional `UPDATE ... WHERE balance >= 80`, a version column)
- Give an anomaly snapshot isolation still allows. (write skew: two doctors both go off call)
- When does adding an index make the system slower overall?
- How do you add an index to a 500 GB table in production without downtime?

## debugging

**Ask:** After Tuesday's deploy a service's p99 latency doubled; p50 is unchanged and CPU is
flat. How do you find the cause?

Points:
- Mitigate first if users are hurt: roll back, or compare a canary with the baseline.
- Bound it: which endpoints, hosts, customers; what else changed then (traffic, data, a
  dependency, configuration), not only the code.
- p99 up with p50 and CPU flat means waiting, not computing: locks, a pool running dry, garbage
  collection pauses, a slow dependency on some requests, retries and timeouts.
- Traces show which span grew; metrics broken down by endpoint and host; logs for errors and
  timeouts; wall-clock (off-CPU) profiles, not only CPU profiles.
- A hypothesis, tested; the deploy's diff; reproduce under load.
- After: a test or an alert that would have caught it, and a blameless review.

Follow-ups:
- What does it tell you that CPU stayed flat?
- Which tool shows where one slow request spent its time?
- Would you roll back before you know the cause? Why?

Deeper:
- The traces show the time in "acquire connection". What could cause it, and how do you tell
  the causes apart?
- How do retries turn a slowdown into an outage, and what bounds them? (backoff with jitter,
  retry budgets, circuit breakers)
- When would you not roll back? (a migration that cannot be undone: roll forward)

## design

**Ask:** Design a rate limiter for a public API: 100 requests a minute per API key, across 20
API servers.

Points:
- Algorithms: fixed window (bursts at the boundaries), sliding window log or counter, token
  bucket (a burst size and a refill rate), leaky bucket.
- Where the state lives: a shared store (Redis) with atomic increments or a script; or limits
  per server (100/20) that trade accuracy for no shared dependency.
- Failure: if the store is down, fail open or closed, and why; the latency of a network hop per
  request; local caches or leases of tokens.
- The answer to the client: 429 with Retry-After and the remaining budget.
- Hot keys, clock skew, several regions (budgets per region, eventual consistency).

Follow-ups:
- With a fixed one-minute window, how many requests can a client make in two seconds?
- Where does the count live when there are 20 servers?
- What does the client see when it is limited?

Deeper:
- Redis adds a millisecond to every request and is a single point of failure. How do you reduce
  both?
- A large customer wants 10,000 requests a minute in bursts. What changes?
- How would it work across two regions?
