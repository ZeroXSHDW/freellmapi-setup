# Todo App - Multiple Implementations

A comprehensive todo app showcasing best practices and patterns for Python todo applications.

## Implementations

1. **CLI Todo App** - Terminal-based using Typer
2. **REST API** - FastAPI with full CRUD operations
3. **TUI** - Text-based UI using Textual (optional, requires installation)

## Features

- Add todos with title and optional description
- List all todos
- Mark todos as complete
- Delete todos
- Persistent storage (SQLite for API, JSON for CLI)
- Input validation
- Proper error handling
- Testing

## Installation

```bash
cd /Users/user/freellmapi-system/todo_app

# Install dependencies (using uv)
uv pip install -r requirements.txt

# Or install manually
uv pip install fastapi uvicorn[standard] pydantic typer httpx pytest
```

## Usage

### CLI Version
```bash
# Add a todo
python -m todo.cli add "Buy groceries"

# List all todos
python -m todo.cli list

# Mark as complete
python -m todo.cli complete 1

# Delete a todo
python -m todo.cli delete 1
```

### API Version
```bash
# Start server
uvicorn todo.api:app --reload --port 8000

# API endpoints (see http://localhost:8000/docs)
GET    /todos          - List all todos
POST   /todos          - Create a todo
GET    /todos/{id}     - Get a specific todo
PUT    /todos/{id}     - Update a todo
DELETE /todos/{id}     - Delete a todo
DELETE /todos          - Delete all todos
```

## Testing

```bash
pytest tests/ -v
```

## Project Structure

```
todo_app/
├── todo/
│   ├── __init__.py
│   ├── models.py          # Data models (Pydantic)
│   ├── store.py           # Data persistence (SQLite/JSON)
│   ├── cli.py             # CLI interface (Typer)
│   └── api.py             # REST API (FastAPI)
├── tests/
│   ├── __init__.py
│   ├── test_models.py
│   └── test_api.py
├── requirements.txt
└── README.md
```

## Key Design Decisions

1. **Separation of Concerns**: Models, persistence, and interfaces are separate
2. **Type Safety**: Pydantic models for validation and IDE support
3. **Dependency Injection**: SQLAlchemy engine for database
4. **Async Support**: FastAPI with async/await for scalability
5. **Testability**: Pure functions and dependency injection for easy testing