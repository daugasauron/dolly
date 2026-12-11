"""Keep-alive connections to the warehouse API, shared by the request threads: a request takes
one and gives it back when it is done, so the service never holds more than `size` open."""
import queue
from contextlib import contextmanager


class PoolExhausted(Exception):
    """No connection came free within the pool's timeout."""


class Pool:
    def __init__(self, connect, size=8, timeout=5.0):
        self.size = size
        self.timeout = timeout
        self._idle = queue.LifoQueue()
        for _ in range(size):
            self._idle.put(connect())

    def acquire(self):
        try:
            return self._idle.get(timeout=self.timeout)
        except queue.Empty:
            raise PoolExhausted(f"no free warehouse connection after {self.timeout:g} s") from None

    def release(self, connection):
        self._idle.put(connection)

    @contextmanager
    def connection(self):
        connection = self.acquire()
        try:
            yield connection
        finally:
            self.release(connection)
