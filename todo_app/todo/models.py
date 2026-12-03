"""Data models for the todo app using Pydantic for validation."""

from typing import Optional
from datetime import datetime
from pydantic import BaseModel, Field, field_validator


class TodoBase(BaseModel):
    """Base schema for todo items."""
    title: str = Field(..., min_length=1, max_length=200, description="Todo title")
    description: Optional[str] = Field(None, max_length=1000, description="Optional description")
    
    @field_validator('title')
    @classmethod
    def title_strip(cls, v: str) -> str:
        """Strip leading/trailing whitespace from title."""
        return v.strip()


class TodoCreate(TodoBase):
    """Schema for creating a new todo."""
    pass


class TodoUpdate(BaseModel):
    """Schema for updating a todo (partial update)."""
    title: Optional[str] = Field(None, min_length=1, max_length=200)
    description: Optional[str] = Field(None, max_length=1000)
    completed: Optional[bool] = None
    
    @field_validator('title')
    @classmethod
    def title_strip(cls, v: str) -> str:
        """Strip leading/trailing whitespace from title."""
        return v.strip()


class TodoInDB(TodoBase):
    """Schema for a todo stored in the database."""
    id: int
    completed: bool = False
    created_at: datetime
    updated_at: datetime
    
    model_config = {"from_attributes": True}


class Todo(TodoInDB):
    """Schema for a todo returned to the user."""
    pass


class TodoList(BaseModel):
    """Schema for a paginated list of todos."""
    todos: list[Todo]
    total: int
    skip: int = 0
    limit: int = 10


class ErrorResponse(BaseModel):
    """Schema for error responses."""
    error: str
    details: Optional[str] = None