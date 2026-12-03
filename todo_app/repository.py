"""Data persistence layer for the todo app."""

import sqlite3
from pathlib import Path
from typing import List, Optional
from models import Todo


class TodoRepository:
    """SQLite-based repository for todo items.
    
    Uses the Repository pattern to abstract data persistence,
    making it easy to switch storage backends.
    """
    
    def __init__(self, db_path: str = "todos.db"):
        """Initialize the repository.
        
        Args:
            db_path: Path to the SQLite database file
        """
        self.db_path = db_path
        self._init_db()
    
    def _init_db(self) -> None:
        """Create the todos table if it doesn't exist."""
        with sqlite3.connect(self.db_path) as conn:
            conn.execute('''
                CREATE TABLE IF NOT EXISTS todos (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    title TEXT NOT NULL,
                    completed INTEGER DEFAULT 0,
                    created_at TEXT DEFAULT CURRENT_TIMESTAMP
                )
            ''')
            conn.commit()
    
    def add(self, todo: Todo) -> Todo:
        """Add a new todo item.
        
        Args:
            todo: The todo to add
            
        Returns:
            The todo with assigned ID
        """
        with sqlite3.connect(self.db_path) as conn:
            cursor = conn.execute(
                'INSERT INTO todos (title, completed, created_at) VALUES (?, ?, ?)',
                (todo.title, int(todo.completed), todo.created_at.isoformat())
            )
            todo.id = cursor.lastrowid
            conn.commit()
        return todo
    
    def list(self, completed: Optional[bool] = None) -> List[Todo]:
        """List all todos, optionally filtered by completion status.
        
        Args:
            completed: If provided, filter by completion status
            
        Returns:
            List of todos
        """
        with sqlite3.connect(self.db_path) as conn:
            if completed is not None:
                rows = conn.execute(
                    'SELECT id, title, completed, created_at FROM todos WHERE completed = ? ORDER BY id DESC',
                    (int(completed),)
                ).fetchall()
            else:
                rows = conn.execute(
                    'SELECT id, title, completed, created_at FROM todos ORDER BY id DESC'
                ).fetchall()
        
        return [
            Todo(
                id=r[0],
                title=r[1],
                completed=bool(r[2]),
                created_at=__import__('datetime').datetime.fromisoformat(r[3])
            )
            for r in rows
        ]
    
    def delete(self, todo_id: int) -> bool:
        """Delete a todo by ID.
        
        Args:
            todo_id: The ID of the todo to delete
            
        Returns:
            True if deleted, False if not found
        """
        with sqlite3.connect(self.db_path) as conn:
            cursor = conn.execute('DELETE FROM todos WHERE id = ?', (todo_id,))
            conn.commit()
            return cursor.rowcount > 0
    
    def update(self, todo_id: int, completed: bool) -> Optional[Todo]:
        """Update a todo's completion status.
        
        Args:
            todo_id: The ID of the todo to update
            completed: New completion status
            
        Returns:
            Updated todo or None if not found
        """
        with sqlite3.connect(self.db_path) as conn:
            cursor = conn.execute(
                'UPDATE todos SET completed = ? WHERE id = ?',
                (int(completed), todo_id)
            )
            conn.commit()
            
            if cursor.rowcount == 0:
                return None
            
            row = conn.execute(
                'SELECT id, title, completed, created_at FROM todos WHERE id = ?',
                (todo_id,)
            ).fetchone()
            
            if row:
                return Todo(
                    id=row[0],
                    title=row[1],
                    completed=bool(row[2]),
                    created_at=__import__('datetime').datetime.fromisoformat(row[3])
                )
            return None
    
    def clear(self) -> int:
        """Delete all todos.
        
        Returns:
            Number of deleted todos
        """
        with sqlite3.connect(self.db_path) as conn:
            cursor = conn.execute('DELETE FROM todos')
            conn.commit()
            return cursor.rowcount