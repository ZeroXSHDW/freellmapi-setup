# Building a Simple Todo App in Python - Complete Guide

## Overview
A todo app is an excellent beginner project that teaches key Python concepts including CLI design, data persistence, testing, and clean architecture. This guide covers building a production-ready todo app.

---

## 1. Best Practices for Python CLI Applications

### Project Structure
```
todo_app/
├── todo_app/
│   ├── __init__.py
│   ├── main.py              # Entry point
│   ├── models.py            # Data models
│   ├── repository.py        # Data persistence layer
│   ├── services.py          # Business logic
│   └── cli.py               # CLI commands
├── tests/
│   ├── __init__.py
│   ├── test_models.py
│   ├── test_repository.py
│   └── test_services.py
├── pyproject.toml           # Modern Python packaging
└── README.md
```

### Key Principles
- **Separation of Concerns**: Split CLI, business logic, and data layers
- **Type Hints**: Use Python 3.8+ type annotations throughout
- **Docstrings**: Document public APIs with Google or NumPy style
- **Error Handling**: Graceful error messages, not stack traces
- **Configuration**: Externalize configuration (storage path, etc.)

---

## 2. Design Patterns

### MVC (Model-View-Controller) Pattern
```python
# Model - Data structure
class Todo:
    id: int
    title: str
    completed: bool
    created_at: datetime


# View - CLI interface (uses Click/Typer)
@click.command()
@click.argument("title")
def add(title: str): ...


# Controller - Business logic coordinator
def add_todo_service(title: str, repo: Repository) -> Todo: ...


# Repository - Data persistence
class TodoRepository: ...
```

### Repository Pattern
Abstracts data persistence, allowing easy switching between storage backends:
```python
from abc import ABC, abstractmethod


class TodoRepository(ABC):
    @abstractmethod
    def add(self, todo: Todo) -> Todo: ...

    @abstractmethod
    def list(self) -> list[Todo]: ...

    @abstractmethod
    def delete(self, todo_id: int) -> bool: ...
```

### CQRS (Command Query Responsibility Segregation)
For more complex apps, separate read and write operations:
- **Commands**: Create, update, delete (write)
- **Queries**: Get, list (read)

---

## 3. Libraries & Frameworks

### CLI Frameworks
| Library | Pros | Cons |
|---------|------|------|
| **Click** | Mature, widely used, extensive docs | More verbose |
| **Typer** | Built on Click, automatic type hints → CLI, great for APIs | Newer, smaller ecosystem |
| **argparse** | Built-in, no dependencies | Verbose, limited features |

### Data Persistence
| Library | Use Case |
|---------|----------|
| **SQLite3** | Built-in, file-based, SQL |
| **TinyDB** | Simple JSON storage |
| **SQLAlchemy** | Full ORM features |
| **Pickle** | Quick serialization (not secure) |
| **JSON files** | Human-readable, portable |

### Testing
| Library | Purpose |
|---------|---------|
| **pytest** | Main testing framework |
| **pytest-cov** | Coverage reporting |
| **hypothesis** | Property-based testing |

### CLI Enhancement
| Library | Purpose |
|---------|---------|
| **rich** | Beautiful terminal formatting |
| **prompt_toolkit** | Advanced prompt features |

---

## 4. Implementation Example

### Using SQLite3 (Built-in - No External Dependencies)

```python
# models.py
from dataclasses import dataclass
from datetime import datetime
from typing import Optional


@dataclass
class Todo:
    id: Optional[int]
    title: str
    completed: bool = False
    created_at: datetime = datetime.now()

    def to_dict(self) -> dict:
        return {
            "id": self.id,
            "title": self.title,
            "completed": self.completed,
            "created_at": self.created_at.isoformat(),
        }

    @classmethod
    def from_dict(cls, data: dict) -> "Todo":
        return cls(
            id=data.get("id"),
            title=data["title"],
            completed=data.get("completed", False),
            created_at=datetime.fromisoformat(
                data.get("created_at", datetime.now().isoformat())
            ),
        )
```

```python
# repository.py
import sqlite3
from pathlib import Path
from typing import List
from models import Todo


class TodoRepository:
    def __init__(self, db_path: str = "todos.db"):
        self.db_path = db_path
        self._init_db()

    def _init_db(self):
        with sqlite3.connect(self.db_path) as conn:
            conn.execute("""
                CREATE TABLE IF NOT EXISTS todos (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    title TEXT NOT NULL,
                    completed INTEGER DEFAULT 0,
                    created_at TEXT DEFAULT CURRENT_TIMESTAMP
                )
            """)

    def add(self, todo: Todo) -> Todo:
        with sqlite3.connect(self.db_path) as conn:
            cursor = conn.execute(
                "INSERT INTO todos (title, completed, created_at) VALUES (?, ?, ?)",
                (todo.title, int(todo.completed), todo.created_at.isoformat()),
            )
            todo.id = cursor.lastrowid
        return todo

    def list(self) -> List[Todo]:
        with sqlite3.connect(self.db_path) as conn:
            rows = conn.execute(
                "SELECT id, title, completed, created_at FROM todos ORDER BY id DESC"
            ).fetchall()
        return [
            Todo(id=r[0], title=r[1], completed=bool(r[2]), created_at=r[3])
            for r in rows
        ]

    def delete(self, todo_id: int) -> bool:
        with sqlite3.connect(self.db_path) as conn:
            cursor = conn.execute("DELETE FROM todos WHERE id = ?", (todo_id,))
            return cursor.rowcount > 0
```

```python
# cli.py (using Click)
import click
from repository import TodoRepository
from models import Todo
from datetime import datetime

repo = TodoRepository()


@click.group()
def cli():
    """A simple todo list manager."""
    pass


@cli.command()
@click.argument("title")
def add(title: str):
    """Add a new todo item."""
    todo = Todo(id=None, title=title, completed=False, created_at=datetime.now())
    todo = repo.add(todo)
    click.echo(f"✓ Added: '{todo.title}' (ID: {todo.id})")


@cli.command()
def list():
    """List all todo items."""
    todos = repo.list()
    if not todos:
        click.echo("No todos found. Add one with 'todo add <title>'")
        return

    for todo in todos:
        status = "✓" if todo.completed else "○"
        click.echo(f"{todo.id}. {status} {todo.title}")


@cli.command()
@click.argument("todo_id", type=int)
def remove(todo_id: int):
    """Remove a todo item by ID."""
    if repo.delete(todo_id):
        click.echo(f"✓ Removed todo #{todo_id}")
    else:
        click.echo(f"✗ Todo #{todo_id} not found", err=True)


if __name__ == "__main__":
    cli()
```

---

## 5. Common Challenges & Solutions

### Challenge 1: Data Persistence
**Problem**: Data loss on app restart
**Solution**: Use file-based SQLite or JSON storage

### Challenge 2: Concurrent Access
**Problem**: Multiple processes can't access SQLite properly
**Solution**: Use SQLite with WAL mode or file locking

### Challenge 3: Input Validation
**Problem**: Invalid titles, empty strings, duplicate IDs
**Solution**: Validate at CLI and repository layers

### Challenge 4: User Experience
**Problem**: No feedback on operations
**Solution**: Use rich library for colored output

### Challenge 5: Testing with Dependencies
**Problem**: Hard to test CLI with database
**Solution**: Dependency injection for repository

---

## 6. Alternatives & Architectures

### Option A: JSON File Storage (Simpler)
```python
import json


class JsonTodoRepository:
    def __init__(self, path: str = "todos.json"):
        self.path = Path(path)
        self.path.touch(exist_ok=True)

    def _read(self) -> list[dict]:
        with open(self.path) as f:
            return json.load(f)

    def _write(self, todos: list[dict]) -> None:
        with open(self.path, "w") as f:
            json.dump(todos, f, indent=2)
```

### Option B: Full Web App with FastAPI
```python
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

app = FastAPI()


class TodoCreate(BaseModel):
    title: str


class Todo(TodoCreate):
    id: int
    completed: bool = False


todos_db = {}
```

### Option C: TUI (Text UI)
```python
from textual.app import App
from textual.widgets import List, ListView


class TodoApp(App):
    def compose(self):
        yield ListView()
```

### Option D: GUI with Tkinter
```python
import tkinter as tk
from tkinter import simpledialog


class TodoGUI:
    def __init__(self, root):
        self.root = root
        # ... GUI setup
```

---

## 7. Testing Strategy

### Unit Tests (pytest)
```python
# tests/test_repository.py
import pytest
import tempfile
from pathlib import Path
from repository import TodoRepository
from models import Todo


@pytest.fixture
def temp_repo():
    with tempfile.TemporaryDirectory() as tmpdir:
        db_path = Path(tmpdir) / "test.db"
        yield TodoRepository(str(db_path))


def test_add_todo(temp_repo):
    todo = Todo(id=None, title="Test todo")
    result = temp_repo.add(todo)
    assert result.id is not None
    assert result.title == "Test todo"


def test_list_todos(temp_repo):
    temp_repo.add(Todo(id=None, title="Todo 1"))
    temp_repo.add(Todo(id=None, title="Todo 2"))
    todos = temp_repo.list()
    assert len(todos) == 2
```

### Integration Tests
Test CLI entry points with subprocess or click.testing

### Test Coverage Goals
- 80%+ line coverage for core logic
- 100% coverage for critical paths

---

## 8. Production Considerations

### Security
- Never use pickle for untrusted data
- Input validation at all layers
- No sensitive data in logs

### Performance
- Index frequently queried columns
- Batch operations for multiple todos
- Consider async for large datasets

### Scalability
- SQLite works well for < 100K todos
- For larger datasets, use PostgreSQL
- Consider caching for frequent reads

### Packaging
Use `pyproject.toml`:
```toml
[project]
name = "todo-app"
version = "0.1.0"
dependencies = ["click>=8.0"]

[project.scripts]
todo = "todo_app.cli:cli"
```

---

## 9. Quick Reference: Library Choices

| Need | Recommended |
|------|-------------|
| Simple CLI, no deps | argparse + sqlite3 |
| Modern CLI with type hints | Typer |
| Beautiful CLI output | Click + Rich |
| Simple JSON storage | JSON files |
| Full-featured storage | SQLite3 (built-in) |
| ORM needs | SQLAlchemy |
| Small project | TinyDB |
| Testing | pytest |

---

## 10. Running the Example

```bash
# Install dependencies
pip install click

# Run the app
python -m todo_app add "Learn Python"
python -m todo_app list
python -m todo_app remove 1
```

---

## Summary

Building a todo app in Python is straightforward but offers opportunities to learn:
1. **Start Simple**: Begin with JSON or CLI-only version
2. **Add Structure**: Introduce repository pattern
3. **Add Tests**: Write unit tests for business logic
4. **Scale Up**: Switch to SQLite or web framework
5. **Polish**: Add CLI enhancements, better UX