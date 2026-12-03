"""Data persistence layer using SQLite with SQLAlchemy."""

import json
from datetime import datetime
from pathlib import Path
from typing import Optional, List
import sqlite3

from todo.models import TodoCreate, TodoUpdate, TodoInDB, Todo
from contextlib import contextmanager


class TodoStore:
    """SQLite-based todo storage with connection pooling."""
    
    def __init__(self, db_path: str = "todos.db"):
        self.db_path = db_path
        self._init_db()
    
    def _init_db(self) -> None:
        """Initialize the database schema."""
        with self._get_connection() as conn:
            conn.execute("""
                CREATE TABLE IF NOT EXISTS todos (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    title TEXT NOT NULL,
                    description TEXT,
                    completed INTEGER DEFAULT 0,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                )
            """)
            conn.execute("CREATE INDEX IF NOT EXISTS idx_todos_completed ON todos(completed)")
            conn.commit()
    
    @contextmanager
    def _get_connection(self):
        """Context manager for database connections."""
        conn = sqlite3.connect(self.db_path)
        conn.row_factory = sqlite3.Row
        try:
            yield conn
        finally:
            conn.close()
    
    def list(self, skip: int = 0, limit: int = 10, completed: Optional[bool] = None) -> List[Todo]:
        """List todos with pagination and optional filter."""
        with self._get_connection() as conn:
            query = "SELECT * FROM todos"
            params: list = []
            
            if completed is not None:
                query += " WHERE completed = ?"
                params.append(1 if completed else 0)
            
            query += " ORDER BY created_at DESC LIMIT ? OFFSET ?"
            params.extend([limit, skip])
            
            cursor = conn.execute(query, params)
            rows = cursor.fetchall()
            
            return [Todo(**dict(row)) for row in rows]
    
    def get(self, todo_id: int) -> Optional[Todo]:
        """Get a specific todo by ID."""
        with self._get_connection() as conn:
            cursor = conn.execute("SELECT * FROM todos WHERE id = ?", (todo_id,))
            row = cursor.fetchone()
            return Todo(**dict(row)) if row else None
    
    def add(self, todo_create: TodoCreate) -> Todo:
        """Create a new todo."""
        now = datetime.utcnow().isoformat()
        with self._get_connection() as conn:
            cursor = conn.execute(
                """
                INSERT INTO todos (title, description, completed, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?)
                """,
                (todo_create.title, todo_create.description, 0, now, now)
            )
            conn.commit()
            todo_id = cursor.lastrowid
            return self.get(todo_id)
    
    def update(self, todo_id: int, todo_update: TodoUpdate) -> Optional[Todo]:
        """Update a todo. Returns None if not found."""
        now = datetime.utcnow().isoformat()
        
        with self._get_connection() as conn:
            # Get existing todo
            existing = self.get(todo_id)
            if not existing:
                return None
            
            # Build update query
            updates = []
            params = []
            
            if todo_update.title is not None:
                updates.append("title = ?")
                params.append(todo_update.title)
            
            if todo_update.description is not None:
                updates.append("description = ?")
                params.append(todo_update.description)
            
            if todo_update.completed is not None:
                updates.append("completed = ?")
                params.append(1 if todo_update.completed else 0)
            
            if not updates:
                return existing
            
            updates.append("updated_at = ?")
            params.append(now)
            params.append(todo_id)
            
            conn.execute(f"UPDATE todos SET {', '.join(updates)} WHERE id = ?", params)
            conn.commit()
            
            return self.get(todo_id)
    
    def delete(self, todo_id: int) -> bool:
        """Delete a todo. Returns True if deleted."""
        with self._get_connection() as conn:
            cursor = conn.execute("DELETE FROM todos WHERE id = ?", (todo_id,))
            conn.commit()
            return cursor.rowcount > 0
    
    def delete_all(self) -> int:
        """Delete all todos. Returns count deleted."""
        with self._get_connection() as conn:
            cursor = conn.execute("DELETE FROM todos")
            conn.commit()
            return cursor.rowcount
    
    def count(self, completed: Optional[bool] = None) -> int:
        """Count todos, optionally filtered by completion status."""
        with self._get_connection() as conn:
            if completed is not None:
                cursor = conn.execute(
                    "SELECT COUNT(*) FROM todos WHERE completed = ?",
                    (1 if completed else 0,)
                )
            else:
                cursor = conn.execute("SELECT COUNT(*) FROM todos")
            return cursor.fetchone()[0]


class JSONTodoStore:
    """JSON file-based todo storage (for CLI simple persistence)."""
    
    def __init__(self, file_path: str = "todos.json"):
        self.file_path = Path(file_path)
        self._data: dict = {"todos": [], "next_id": 1}
        self._load()
    
    def _load(self) -> None:
        """Load data from JSON file."""
        if self.file_path.exists():
            with open(self.file_path, 'r') as f:
                self._data = json.load(f)
    
    def _save(self) -> None:
        """Save data to JSON file."""
        with open(self.file_path, 'w') as f:
            json.dump(self._data, f, indent=2, default=str)
    
    def _todo_to_dict(self, todo: Todo) -> dict:
        """Convert Todo to dictionary for JSON storage."""
        return {
            "id": todo.id,
            "title": todo.title,
            "description": todo.description,
            "completed": todo.completed,
            "created_at": todo.created_at.isoformat(),
            "updated_at": todo.updated_at.isoformat()
        }
    
    def list(self) -> List[Todo]:
        """List all todos."""
        todos = []
        for todo_data in self._data["todos"]:
            # Convert string timestamps to datetime
            todo_data["created_at"] = datetime.fromisoformat(todo_data["created_at"])
            todo_data["updated_at"] = datetime.fromisoformat(todo_data["updated_at"])
            todos.append(Todo(**todo_data))
        return todos
    
    def add(self, todo_create: TodoCreate) -> Todo:
        """Create a new todo."""
        now = datetime.utcnow()
        todo = Todo(
            id=self._data["next_id"],
            **todo_create.model_dump(),
            completed=False,
            created_at=now,
            updated_at=now
        )
        
        self._data["todos"].append(self._todo_to_dict(todo))
        self._data["next_id"] += 1
        self._save()
        
        return todo
    
    def get(self, todo_id: int) -> Optional[Todo]:
        """Get a specific todo by ID."""
        for todo_data in self._data["todos"]:
            if todo_data["id"] == todo_id:
                todo_data["created_at"] = datetime.fromisoformat(todo_data["created_at"])
                todo_data["updated_at"] = datetime.fromisoformat(todo_data["updated_at"])
                return Todo(**todo_data)
        return None
    
    def update(self, todo_id: int, todo_update: TodoUpdate) -> Optional[Todo]:
        """Update a todo."""
        for i, todo_data in enumerate(self._data["todos"]):
            if todo_data["id"] == todo_id:
                # Update fields
                if todo_update.title is not None:
                    todo_data["title"] = todo_update.title
                if todo_update.description is not None:
                    todo_data["description"] = todo_update.description
                if todo_update.completed is not None:
                    todo_data["completed"] = todo_update.completed
                todo_data["updated_at"] = datetime.utcnow().isoformat()
                
                self._save()
                todo_data["created_at"] = datetime.fromisoformat(todo_data["created_at"])
                todo_data["updated_at"] = datetime.fromisoformat(todo_data["updated_at"])
                return Todo(**todo_data)
        return None
    
    def delete(self, todo_id: int) -> bool:
        """Delete a todo."""
        for i, todo_data in enumerate(self._data["todos"]):
            if todo_data["id"] == todo_id:
                self._data["todos"].pop(i)
                self._save()
                return True
        return False
    
    def delete_all(self) -> int:
        """Delete all todos."""
        count = len(self._data["todos"])
        self._data["todos"] = []
        self._save()
        return count


# Global store instances
_todo_store: Optional[TodoStore] = None


def get_todo_store(db_path: str = "todos.db") -> TodoStore:
    """Get or create the global todo store instance."""
    global _todo_store
    if _todo_store is None:
        _todo_store = TodoStore(db_path)
    return _todo_store