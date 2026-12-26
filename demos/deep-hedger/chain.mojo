"""A chain of a day's quotes, a text file."""

from std.pathlib import Path


def decimal(text: String) -> Float64:
    """A decimal number as printf writes it."""
    var value = Float64(0)
    var scale = Float64(1)
    var negative = False
    var fraction = False
    var exponent = 0
    var exponent_sign = 1
    var in_exponent = False
    for byte in text.as_bytes():
        var ch = Int(byte)
        if ch == 45:
            if in_exponent:
                exponent_sign = -1
            else:
                negative = True
        elif ch == 46:
            fraction = True
        elif ch == 101 or ch == 69:
            in_exponent = True
        elif ch >= 48 and ch <= 57:
            if in_exponent:
                exponent = exponent * 10 + ch - 48
            else:
                value = value * 10 + Float64(ch - 48)
                if fraction:
                    scale *= 10
    value /= scale
    for _ in range(exponent):
        value = value * 10 if exponent_sign > 0 else value / 10
    return -value if negative else value


@fieldwise_init
struct Contract(ImplicitlyCopyable, Movable):
    var strike: Float32  # Over the forward, like the prices.
    var expiry: Int  # Which of the expiries.
    var call: Bool
    var bid: Float32
    var ask: Float32
    var traded: Float32  # -1: not known.


struct Chain(Movable):
    """
    cost C tick K                  what a trade of the stock costs, the options' tick, over the forward
    state KEEP SWING LEAN LEVEL    how volatility keeps, answers a day and leans, and a usual day's
                                   move, from the stock's own past
    days D1 D2 ...                 each expiry's business day, increasing
    monthly E1 E2 ...              which expiries are monthly ones, on a third Friday; may be missing
    past DAYS USUAL LEAN           the stock's own moves over so many days: deviation and skewness
    made U1 U2 ...                 a made-up chain's: the usual day's move it was made with, up to each expiry
    name SYMBOL SPOT DAY TIME...   whose quotes, the stock, when they were made (2026-11-19 16:00 New York)
    STRIKE EXPIRY CALL(1|-1) BID ASK [TRADED]    a line a contract; TRADED: contracts traded that
                                   day and open
    """

    var cost: Float32
    var tick: Float32
    var state: List[Float32]
    var days: List[Int]
    var monthly: List[Int]
    var contracts: List[Contract]
    var past_days: Int
    var past_usual: Float32
    var past_lean: Float32
    var made: List[Float32]
    var name: String
    var spot: Float32
    var day: String

    def __init__(out self, path: String) raises:
        self.cost = 0
        self.tick = 0
        self.state = List[Float32]()
        self.days = List[Int]()
        self.monthly = List[Int]()
        self.contracts = List[Contract]()
        self.past_days = 21
        self.past_usual = 0
        self.past_lean = 0
        self.made = List[Float32]()
        self.name = String()
        self.spot = 100
        self.day = String()
        for line in Path(path).read_text().split("\n"):
            var words = List[String]()
            for word in line.split(" "):
                if word.byte_length() > 0:
                    words.append(String(word))
            if len(words) == 0:
                continue
            if words[0] == "cost":
                self.cost = Float32(decimal(words[1]))
                self.tick = Float32(decimal(words[3]))
            elif words[0] == "state":
                for i in range(1, 5):
                    self.state.append(Float32(decimal(words[i])))
            elif words[0] == "days":
                for i in range(1, len(words)):
                    self.days.append(Int(decimal(words[i])))
            elif words[0] == "monthly":
                for i in range(1, len(words)):
                    self.monthly.append(Int(decimal(words[i])))
            elif words[0] == "past":
                self.past_days = Int(decimal(words[1]))
                self.past_usual = Float32(decimal(words[2]))
                self.past_lean = Float32(decimal(words[3]))
            elif words[0] == "made":
                for i in range(1, len(words)):
                    self.made.append(Float32(decimal(words[i])))
            elif words[0] == "name":
                self.name = words[1].copy()
                self.spot = Float32(decimal(words[2]))
                self.day = String(" ").join(words[3:])
            else:
                self.contracts.append(
                    Contract(
                        Float32(decimal(words[0])), Int(decimal(words[1])), decimal(words[2]) > 0,
                        Float32(decimal(words[3])), Float32(decimal(words[4])),
                        Float32(decimal(words[5])) if len(words) > 5 else Float32(-1),
                    )
                )

    def last(self) -> Int:
        return self.days[len(self.days) - 1]

    def nearest(self, expiry: Int, call: Bool) -> Int:
        """The expiry's contract nearest the money, -1 where it has none."""
        var best = -1
        for m in range(len(self.contracts)):
            var c = self.contracts[m]
            if c.expiry == expiry and c.call == call and (best < 0 or abs(c.strike - 1) < abs(self.contracts[best].strike - 1)):
                best = m
        return best

    def strikes(self, expiry: Int) -> Tuple[Float32, Float32]:
        """The lowest and the highest of the expiry's, with a little room."""
        var ends = self.quoted_strikes(expiry)
        var room = 0.04 * (ends[1] - ends[0])
        return (ends[0] - room, ends[1] + room)

    def quoted_strikes(self, expiry: Int) -> Tuple[Float32, Float32]:
        var low = Float32(1e9)
        var high = Float32(0)
        for c in self.contracts:
            if c.expiry == expiry:
                low = min(low, c.strike)
                high = max(high, c.strike)
        return (low, high)
