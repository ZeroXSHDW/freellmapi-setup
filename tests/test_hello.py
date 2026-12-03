"""Tests for the hello_world function."""

import pytest

from src.hello import hello_world


class TestHelloWorld:
    """Test suite for hello_world function."""

    def test_default_greeting(self) -> None:
        """Test hello_world with default name parameter."""
        result = hello_world()
        assert result == "Hello, World!"

    def test_custom_name(self) -> None:
        """Test hello_world with custom name."""
        result = hello_world("Alice")
        assert result == "Hello, Alice!"

    def test_name_with_spaces(self) -> None:
        """Test hello_world with multi-word name."""
        result = hello_world("John Doe")
        assert result == "Hello, John Doe!"

    def test_name_with_special_characters(self) -> None:
        """Test hello_world with special characters in name."""
        result = hello_world("Jóse")
        assert result == "Hello, Jóse!"

    def test_empty_string_name(self) -> None:
        """Test hello_world with empty string name."""
        result = hello_world("")
        assert result == "Hello, !"

    def test_return_type_is_string(self) -> None:
        """Test that hello_world returns a string."""
        result = hello_world("Test")
        assert isinstance(result, str)

    @pytest.mark.parametrize(
        "name,expected",
        [
            ("World", "Hello, World!"),
            ("Python", "Hello, Python!"),
            ("User", "Hello, User!"),
            ("", "Hello, !"),
        ],
    )
    def test_parametrized_names(self, name: str, expected: str) -> None:
        """Test hello_world with various name inputs."""
        assert hello_world(name) == expected
