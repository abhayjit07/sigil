from src.utils import cents_to_str, slugify


def test_cents():
    assert cents_to_str(1234) == "12.34"


def test_slug():
    assert slugify("Hello World") == "hello-world"
