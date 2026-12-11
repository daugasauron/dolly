import unittest

from stock.pool import Pool, PoolExhausted


class PoolTest(unittest.TestCase):
    def test_a_released_connection_is_taken_again(self):
        pool = Pool(object, size=1, timeout=0.01)
        first = pool.acquire()
        pool.release(first)
        self.assertIs(pool.acquire(), first)

    def test_acquire_waits_then_gives_up(self):
        pool = Pool(object, size=1, timeout=0.01)
        pool.acquire()
        with self.assertRaises(PoolExhausted):
            pool.acquire()

    def test_connection_is_given_back_after_an_error(self):
        pool = Pool(object, size=1, timeout=0.01)
        with self.assertRaises(KeyError):
            with pool.connection():
                raise KeyError("boom")
        pool.acquire()


if __name__ == "__main__":
    unittest.main()
