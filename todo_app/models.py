"""Data models for the todo app."""

from dataclasses import dataclass
from datetime import datetime
from typing import Optional


@dataclass
class Todo:
    """Represents a single todo item.
    
    Attributes:
        id: Unique identifier (assigned by repository)
        title: The todo description
        completed: Whether the todo is done
        created_at: When the todo was created
    """
    id: Optional[int]
    title: str
    completed: bool = False
    created_at: datetime = datetime.now()
    
    def to_dict(self) -> dict:
        """Convert todo to dictionary for storage."""
        return {
            'id': self.id,
            'title': self.title,
            'completed': self.completed,
            'created_at': self.created_at.isoformat()
        }
    
    @classmethod
    def from_dict(cls, data: dict) -> 'Todo':
        """Create a Todo from a dictionary."""
        return cls(
            id=data.get('id'),
            title=data['title'],
            completed=data.get('completed', False),
            created_at=datetime.fromisoformat(
                data.get('created_at', datetime.now().isoformat())
            )
        )
    
    def __str__(self) -> str:
        status = "✓" if self.completed else "○"
        return f"{status} {self.title}"