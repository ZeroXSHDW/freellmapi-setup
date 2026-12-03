#!/usr/bin/env python3
"""
CLI Todo App - Best Practices Implementation

Patterns used:
- Command Pattern (argparse subcommands)
- Repository Pattern (data persistence layer)
- Model-View separation
- Type hints throughout
- Error handling with context
"""

import argparse
import json
from dataclasses import dataclass, asdict
from datetime import datetime
from pathlib import Path
from typing import Optional, List
import sys


@dataclass
class TodoItem:
    """Domain model with validation"""
    id: int
    text: str
    created_at: str
    completed: bool = False
    completed_at: Optional[str] = None
    
    def to_dict(self) -> dict:
        return asdict(self)
    
    @classmethod
    def from_dict(cls, data: dict) -> 'TodoItem':
        return cls(**data)


class TodoRepository:
    """Repository pattern for data persistence"""
    
    def __init__(self, storage_path: str = "~/.todo/todos.json"):
        self.path = Path(storage_path).expanduser()
        self.path.parent.mkdir(parents=True, exist_ok=True)
    
    def _load(self) -> List[TodoItem]:
        """Load todos from storage with error handling"""
        if not self.path.exists():
            return []
        
        try:
            with open(self.path, 'r') as f:
                data = json.load(f)
            return [TodoItem.from_dict(item) for item in data]
        except (json.JSONDecodeError, KeyError) as e:
            print(f"Warning: Corrupted data file, starting fresh", file=sys.stderr)
            return []
    
    def _save(self, todos: List[TodoItem]) -> None:
        """Save todos atomically using temp file"""
        temp_path = self.path.with_suffix('.tmp')
        data = [item.to_dict() for item in todos]
        
        with open(temp_path, 'w') as f:
            json.dump(data, f, indent=2)
        
        temp_path.replace(self.path)
    
    def get_all(self) -> List[TodoItem]:
        return self._load()
    
    def add(self, item: TodoItem) -> None:
        todos = self.get_all()
        todos.append(item)
        self._save(todos)
    
    def remove(self, todo_id: int) -> bool:
        todos = self.get_all()
        filtered = [t for t in todos if t.id != todo_id]
        
        if len(filtered) == len(todos):
            return False  # Not found
        
        self._save(filtered)
        return True
    
    def update(self, item: TodoItem) -> None:
        todos = self.get_all()
        for i, t in enumerate(todos):
            if t.id == item.id:
                todos[i] = item
                break
        self._save(todos)


class TodoService:
    """Business logic layer"""
    
    def __init__(self, repo: TodoRepository):
        self.repo = repo
        self._last_id = 0
    
    def _get_next_id(self) -> int:
        todos = self.repo.get_all()
        if not todos:
            return 1
        return max(t.id for t in todos) + 1
    
    def add(self, text: str) -> TodoItem:
        item = TodoItem(
            id=self._get_next_id(),
            text=text,
            created_at=datetime.now().isoformat()
        )
        self.repo.add(item)
        return item
    
    def list(self, show_all: bool = True) -> List[TodoItem]:
        todos = self.repo.get_all()
        if show_all:
            return todos
        return [t for t in todos if not t.completed]
    
    def remove(self, todo_id: int) -> bool:
        return self.repo.remove(todo_id)
    
    def toggle_complete(self, todo_id: int) -> Optional[TodoItem]:
        todos = self.repo.get_all()
        for t in todos:
            if t.id == todo_id:
                t.completed = not t.completed
                t.completed_at = datetime.now().isoformat() if t.completed else None
                self.repo.update(t)
                return t
        return None


class TodoView:
    """Presentation layer - separates UI from business logic"""
    
    @staticmethod
    def show_added(item: TodoItem) -> None:
        print(f"Added: [{item.id}] {item.text}")
    
    @staticmethod
    def show_removed(todo_id: int) -> None:
        print(f"Removed todo #{todo_id}")
    
    @staticmethod
    def show_not_found(todo_id: int) -> None:
        print(f"Todo #{todo_id} not found", file=sys.stderr)
    
    @staticmethod
    def show_list(todos: List[TodoItem]) -> None:
        if not todos:
            print("No todos found. Add one with: todo add 'your task'")
            return
        
        for t in todos:
            status = "✓" if t.completed else " "
            print(f"[{status}] [{t.id}] {t.text}")
    
    @staticmethod
    def show_error(message: str) -> None:
        print(f"Error: {message}", file=sys.stderr)


def create_parser() -> argparse.ArgumentParser:
    """Create argument parser following best practices"""
    parser = argparse.ArgumentParser(
        prog='todo',
        description='Simple todo list manager',
        epilog='Example: todo add "Buy groceries" && todo list'
    )
    
    subparsers = parser.add_subparsers(dest='command', help='Available commands')
    
    # Add command
    add_parser = subparsers.add_parser('add', help='Add a new todo item')
    add_parser.add_argument('text', help='Todo item description')
    
    # List command
    list_parser = subparsers.add_parser('list', help='List todos')
    list_parser.add_argument('-a', '--all', action='store_true',
                            help='Include completed items')
    
    # Remove command
    rm_parser = subparsers.add_parser('remove', help='Remove a todo by ID')
    rm_parser.add_argument('id', type=int, help='Todo ID to remove')
    
    # Complete command
    done_parser = subparsers.add_parser('done', help='Toggle completion status')
    done_parser.add_argument('id', type=int, help='Todo ID to toggle')
    
    return parser


def main():
    """Main entry point with argument parsing"""
    parser = create_parser()
    args = parser.parse_args()
    
    if not args.command:
        parser.print_help()
        return 0
    
    repo = TodoRepository()
    service = TodoService(repo)
    
    try:
        if args.command == 'add':
            item = service.add(args.text)
            TodoView.show_added(item)
        
        elif args.command == 'list':
            todos = service.list(show_all=args.all)
            TodoView.show_list(todos)
        
        elif args.command == 'remove':
            if service.remove(args.id):
                TodoView.show_removed(args.id)
            else:
                TodoView.show_not_found(args.id)
                return 1
        
        elif args.command == 'done':
            item = service.toggle_complete(args.id)
            if item:
                status = "completed" if item.completed else "marked incomplete"
                print(f"Marked todo #{args.id} as {status}")
            else:
                TodoView.show_not_found(args.id)
                return 1
    
    except KeyboardInterrupt:
        print("\nCancelled", file=sys.stderr)
        return 130
    except Exception as e:
        TodoView.show_error(str(e))
        return 1
    
    return 0


if __name__ == '__main__':
    sys.exit(main())