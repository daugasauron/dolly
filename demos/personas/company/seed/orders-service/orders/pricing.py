"""Order quotes: the lines' subtotal, shipping and VAT, all in integer cents."""
from dataclasses import dataclass

VAT_PERCENT = 20
SHIPPING = 4_90
FREE_SHIPPING_FROM = 50_00


class PricingError(ValueError):
    """An order the service cannot price; the API answers it with 400."""


@dataclass(frozen=True)
class Line:
    sku: str
    unit_price: int
    quantity: int


@dataclass(frozen=True)
class Quote:
    subtotal: int
    shipping: int
    vat: int
    total: int


def round_half_up(numerator: int, denominator: int) -> int:
    """numerator / denominator rounded to the nearest integer, halves away from zero."""
    quotient, remainder = divmod(abs(numerator), denominator)
    rounded = quotient + (2 * remainder >= denominator)
    return rounded if numerator >= 0 else -rounded


def quote(lines: list[Line]) -> Quote:
    """The quote of an order's lines; shipping is free from FREE_SHIPPING_FROM."""
    if not lines:
        raise PricingError("an order needs at least one line")
    for line in lines:
        if line.quantity < 1:
            raise PricingError(f"{line.sku}: quantity must be at least 1")
        if line.unit_price < 0:
            raise PricingError(f"{line.sku}: unit_price must not be negative")
    subtotal = sum(line.unit_price * line.quantity for line in lines)
    shipping = 0 if subtotal >= FREE_SHIPPING_FROM else SHIPPING
    vat = round_half_up((subtotal + shipping) * VAT_PERCENT, 100)
    return Quote(subtotal, shipping, vat, subtotal + shipping + vat)
