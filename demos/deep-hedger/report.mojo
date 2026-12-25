"""What the fit tells the screen after a step, as floats down a pipe, and what the screen asks of it,
a line in a file."""

comptime MAGIC = Float32(1234567)
comptime HEAD = 16
# The head's words.
comptime SIZE = 1  # All of the report's floats.
comptime STEP = 2
comptime PLANNED = 3
comptime LEVEL = 4
comptime SPANS_ = 5
comptime COUNT = 6
comptime DAYS_ = 7
comptime SHOWN_CONTRACT = 8  # -1: none.
comptime USUAL = 9  # The futures' deviation over `Chain.past_days`, and its lean (skewness).
comptime LEAN_ = 10
comptime TOOK = 11  # Milliseconds of the step.
comptime QUOTED = 4  # Worth, bid, ask, what a sold book is off by.
