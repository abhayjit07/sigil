from src.models import User


def test_user():
    assert User(1, "a", "a@x.org").name == "a"
