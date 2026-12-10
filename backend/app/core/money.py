"""Integer-paise money arithmetic, Indian grouping INR formatting, and amount in words."""

from decimal import ROUND_HALF_UP, Decimal

_ONES = [
    "",
    "One",
    "Two",
    "Three",
    "Four",
    "Five",
    "Six",
    "Seven",
    "Eight",
    "Nine",
    "Ten",
    "Eleven",
    "Twelve",
    "Thirteen",
    "Fourteen",
    "Fifteen",
    "Sixteen",
    "Seventeen",
    "Eighteen",
    "Nineteen",
]

_TENS = [
    "",
    "",
    "Twenty",
    "Thirty",
    "Forty",
    "Fifty",
    "Sixty",
    "Seventy",
    "Eighty",
    "Ninety",
]


def to_paise(rupees: Decimal | int | str) -> int:
    """Convert a rupee amount (never float) to integer paise."""
    if isinstance(rupees, float):
        raise TypeError("Floats are forbidden for money; pass Decimal, int, or str.")
    dec = Decimal(str(rupees))
    return int((dec * 100).quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def round_nearest_rupee_paise(paise: int) -> int:
    """Round paise to the nearest whole rupee (100 paise) using half-up rounding."""
    rupees = (Decimal(paise) / Decimal(100)).quantize(Decimal("1"), rounding=ROUND_HALF_UP)
    return int(rupees) * 100


def _indian_group_digits(integer_str: str) -> str:
    if len(integer_str) <= 3:
        return integer_str
    last_three = integer_str[-3:]
    rest = integer_str[:-3]
    groups: list[str] = []
    while len(rest) > 2:
        groups.append(rest[-2:])
        rest = rest[:-2]
    if rest:
        groups.append(rest)
    groups.reverse()
    return f"{','.join(groups)},{last_three}"


def format_inr(
    paise: int,
    *,
    symbol: str = "₹",
    include_paise: bool | None = None,
) -> str:
    """Format integer paise with Indian numbering (e.g., ₹1,24,500 or ₹6,682.50)."""
    sign = "-" if paise < 0 else ""
    abs_paise = abs(paise)
    rupees = abs_paise // 100
    rem = abs_paise % 100
    grouped = _indian_group_digits(str(rupees))
    show_paise = (rem != 0) if include_paise is None else include_paise
    if show_paise:
        return f"{sign}{symbol}{grouped}.{rem:02d}"
    return f"{sign}{symbol}{grouped}"


def _two_digit_words(n: int) -> str:
    if n == 0:
        return ""
    if n < 20:
        return _ONES[n]
    tens = _TENS[n // 10]
    ones = _ONES[n % 10]
    return f"{tens}-{ones}" if ones else tens


def _three_digit_words(n: int) -> str:
    hundreds = n // 100
    rem = n % 100
    parts: list[str] = []
    if hundreds:
        parts.append(f"{_ONES[hundreds]} Hundred")
    if rem:
        if parts:
            parts.append("and")
        parts.append(_two_digit_words(rem))
    return " ".join(parts)


def _indian_int_words(n: int) -> str:
    if n == 0:
        return "Zero"
    parts: list[str] = []
    crore = n // 10_000_000
    n %= 10_000_000
    lakh = n // 100_000
    n %= 100_000
    thousand = n // 1_000
    n %= 1_000

    if crore:
        parts.append(f"{_indian_int_words(crore)} Crore")
    if lakh:
        parts.append(f"{_two_digit_words(lakh)} Lakh")
    if thousand:
        parts.append(f"{_two_digit_words(thousand)} Thousand")
    if n:
        if parts and n < 100:
            parts.append("and")
        parts.append(_three_digit_words(n))
    return " ".join(parts)


def amount_in_words_inr(paise: int) -> str:
    """Return Indian-English currency wording suitable for GST tax invoices."""
    if paise < 0:
        return f"Minus {amount_in_words_inr(abs(paise))}"
    rupees = paise // 100
    rem_paise = paise % 100
    rupee_words = _indian_int_words(rupees)
    if rem_paise == 0:
        return f"Rupees {rupee_words} Only"
    paise_words = _two_digit_words(rem_paise)
    return f"Rupees {rupee_words} and {paise_words} Paise Only"
