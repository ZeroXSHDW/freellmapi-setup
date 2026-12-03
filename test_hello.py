from hello import hello_world


def test_hello_world_default():
    assert hello_world() == "Hello, World!"


def test_hello_world_custom():
    assert hello_world("Python") == "Hello, Python!"


def test_hello_world_empty():
    assert hello_world("") == "Hello, !"
