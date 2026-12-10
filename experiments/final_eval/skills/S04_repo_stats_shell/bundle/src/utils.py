def cents_to_str(c):
    return f"{c // 100}.{c % 100:02d}"


def slugify(s):
    return "-".join(s.lower().split())
