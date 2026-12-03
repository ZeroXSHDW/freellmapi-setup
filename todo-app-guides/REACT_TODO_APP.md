# React Todo App - Complete Implementation Guide

## Overview
A modern React todo app with TypeScript, following component-first architecture and state management best practices.

## Prerequisites
- Node.js 18+ 
- npm or yarn
- React 18+
- TypeScript 5+

## Project Setup

```bash
npx create-react-app todo-app --template typescript
cd todo-app
```

## File Structure
```
src/
├── components/
│   ├── TodoList.tsx
│   ├── TodoItem.tsx
│   └── TodoForm.tsx
├── types/
│   └── todo.ts
├── utils/
│   └── localStorage.ts
├── hooks/
│   └── useTodos.ts
├── App.tsx
└── index.css
```

## Type Definitions (src/types/todo.ts)
```typescript
export interface Todo {
  id: string;
  text: string;
  completed: boolean;
  createdAt: Date;
  priority: 'low' | 'medium' | 'high';
  dueDate?: Date;
}

export interface TodoFormState {
  text: string;
  priority: 'low' | 'medium' | 'high';
  dueDate: string;
}
```

## Custom Hook (src/hooks/useTodos.ts)
```typescript
import { useState, useEffect } from 'react';
import { Todo } from '../types/todo';

const STORAGE_KEY = 'todos';

export const useTodos = () => {
  const [todos, setTodos] = useState<Todo[]>([]);

  useEffect(() => {
    const stored = localStorage.getItem(STORAGE_KEY);
    if (stored) {
      setTodos(JSON.parse(stored));
    }
  }, []);

  const saveTodos = (newTodos: Todo[]) => {
    setTodos(newTodos);
    localStorage.setItem(STORAGE_KEY, JSON.stringify(newTodos));
  };

  const addTodo = (text: string, priority: 'low' | 'medium' | 'high', dueDate?: string) => {
    const newTodo: Todo = {
      id: crypto.randomUUID(),
      text,
      completed: false,
      createdAt: new Date(),
      priority,
      dueDate: dueDate ? new Date(dueDate) : undefined
    };
    saveTodos([...todos, newTodo]);
  };

  const toggleTodo = (id: string) => {
    const updatedTodos = todos.map(todo =>
      todo.id === id ? { ...todo, completed: !todo.completed } : todo
    );
    saveTodos(updatedTodos);
  };

  const deleteTodo = (id: string) => {
    saveTodos(todos.filter(todo => todo.id !== id));
  };

  const updateTodo = (id: string, updates: Partial<Todo>) => {
    const updatedTodos = todos.map(todo =>
      todo.id === id ? { ...todo, ...updates } : todo
    );
    saveTodos(updatedTodos);
  };

  return { todos, addTodo, toggleTodo, deleteTodo, updateTodo };
};
```

## Todo Form Component (src/components/TodoForm.tsx)
```typescript
import { useState } from 'react';
import { useTodos } from '../hooks/useTodos';

export const TodoForm = () => {
  const [text, setText] = useState('');
  const [priority, setPriority] = useState<'low' | 'medium' | 'high'>('medium');
  const [dueDate, setDueDate] = useState('');
  const [error, setError] = useState('');

  const { addTodo } = useTodos();

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    
    if (!text.trim()) {
      setError('Todo text cannot be empty');
      return;
    }

    addTodo(text, priority, dueDate || undefined);
    setText('');
    setPriority('medium');
    setDueDate('');
    setError('');
  };

  return (
    <form onSubmit={handleSubmit} className="todo-form">
      <div className="form-group">
        <input
          type="text"
          value={text}
          onChange={(e) => setText(e.target.value)}
          placeholder="What needs to be done?"
          className="todo-input"
          aria-label="Todo text"
        />
        {error && <span className="error">{error}</span>}
      </div>
      
      <div className="form-row">
        <select 
          value={priority} 
          onChange={(e) => setPriority(e.target.value as any)}
          aria-label="Priority"
        >
          <option value="low">Low</option>
          <option value="medium">Medium</option>
          <option value="high">High</option>
        </select>
        
        <input
          type="date"
          value={dueDate}
          onChange={(e) => setDueDate(e.target.value)}
          className="date-input"
        />
      </div>
      
      <button type="submit" className="add-button">Add</button>
    </form>
  );
};
```

## Todo Item Component (src/components/TodoItem.tsx)
```typescript
import { Todo } from '../types/todo';

interface TodoItemProps {
  todo: Todo;
  onToggle: (id: string) => void;
  onDelete: (id: string) => void;
  onUpdate: (id: string, updates: Partial<Todo>) => void;
}

export const TodoItem = ({ todo, onToggle, onDelete, onUpdate }: TodoItemProps) => {
  const getPriorityColor = (priority: string) => {
    switch (priority) {
      case 'high': return '#ff4444';
      case 'medium': return '#ffaa00';
      case 'low': return '#44aa44';
      default: return '#666';
    }
  };

  return (
    <div className="todo-item" style={{ borderLeft: `4px solid ${getPriorityColor(todo.priority)}` }}>
      <div className="todo-content">
        <input
          type="checkbox"
          checked={todo.completed}
          onChange={() => onToggle(todo.id)}
          aria-label={`Mark todo "${todo.text}" as ${todo.completed ? 'incomplete' : 'complete'}`}
        />
        
        <div className="todo-text-container">
          <span className={todo.completed ? 'completed' : ''}>{todo.text}</span>
          
          {todo.dueDate && (
            <small className="due-date">
              Due: {todo.dueDate.toLocaleDateString()}
            </small>
          )}
        </div>
        
        <select
          value={todo.priority}
          onChange={(e) => onUpdate(todo.id, { priority: e.target.value as any })}
          aria-label="Change priority"
        >
          <option value="low">Low</option>
          <option value="medium">Medium</option>
          <option value="high">High</option>
        </select>
      </div>
      
      <button 
        onClick={() => onDelete(todo.id)}
        className="delete-button"
        aria-label="Delete todo"
      >
        ×
      </button>
    </div>
  );
};
```

## Todo List Component (src/components/TodoList.tsx)
```typescript
import { useTodos } from '../hooks/useTodos';
import { TodoItem } from './TodoItem';

export const TodoList = () => {
  const { todos, toggleTodo, deleteTodo, updateTodo } = useTodos();
  
  const activeTodos = todos.filter(todo => !todo.completed);
  const completedTodos = todos.filter(todo => todo.completed);

  return (
    <div className="todo-list">
      <section className="active-todos">
        <h2>Active ({activeTodos.length})</h2>
        {activeTodos.map(todo => (
          <TodoItem
            key={todo.id}
            todo={todo}
            onToggle={toggleTodo}
            onDelete={deleteTodo}
            onUpdate={updateTodo}
          />
        ))}
      </section>

      {completedTodos.length > 0 && (
        <section className="completed-todos">
          <h2>Completed ({completedTodos.length})</h2>
          {completedTodos.map(todo => (
            <TodoItem
              key={todo.id}
              todo={todo}
              onToggle={toggleTodo}
              onDelete={deleteTodo}
              onUpdate={updateTodo}
            />
          ))}
        </section>
      )}
    </div>
  );
};
```

## Main App Component (src/App.tsx)
```typescript
import { TodoList } from './components/TodoList';
import { TodoForm } from './components/TodoForm';
import './App.css';

function App() {
  return (
    <div className="app">
      <header className="app-header">
        <h1>📝 Todo App</h1>
        <p>Organize your tasks with priority management</p>
      </header>
      
      <main className="app-main">
        <TodoForm />
        <TodoList />
      </main>
      
      <footer className="app-footer">
        <p>Built with React and TypeScript</p>
      </footer>
    </div>
  );
}

export default App;
```

## CSS Styling (src/App.css)
```css
* {
  box-sizing: border-box;
  margin: 0;
  padding: 0;
}

:root {
  --primary: #4f46e5;
  --primary-dark: #4338ca;
  --success: #10b981;
  --warning: #f59e0b;
  --danger: #ef4444;
  --gray-100: #f3f4f6;
  --gray-200: #e5e7eb;
  --gray-800: #1f2937;
  --border-radius: 8px;
  --shadow: 0 1px 3px rgba(0,0,0,0.1);
}

body {
  font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
  line-height: 1.6;
  color: var(--gray-800);
  background-color: #f9fafb;
}

.app {
  max-width: 600px;
  margin: 0 auto;
  padding: 2rem;
  min-height: 100vh;
}

.app-header {
  text-align: center;
  margin-bottom: 2rem;
}

.app-header h1 {
  font-size: 2rem;
  margin-bottom: 0.5rem;
}

.form-group {
  display: flex;
  gap: 0.5rem;
  margin-bottom: 1rem;
}

.todo-input {
  flex: 1;
  padding: 0.75rem;
  border: 1px solid var(--gray-200);
  border-radius: var(--border-radius);
  font-size: 1rem;
  outline: none;
  transition: border-color 0.2s;
}

.todo-input:focus {
  border-color: var(--primary);
  box-shadow: 0 0 0 3px rgba(99, 102, 241, 0.1);
}

.form-row {
  display: flex;
  gap: 0.5rem;
  margin-bottom: 1rem;
}

form select, form input {
  padding: 0.75rem;
  border: 1px solid var(--gray-200);
  border-radius: var(--border-radius);
  background: white;
  cursor: pointer;
}

.add-button {
  width: 100%;
  padding: 0.75rem;
  background: var(--primary);
  color: white;
  border: none;
  border-radius: var(--border-radius);
  font-size: 1rem;
  font-weight: 500;
  cursor: pointer;
  transition: background-color 0.2s;
}

.add-button:hover {
  background: var(--primary-dark);
}

.todo-item {
  background: white;
  padding: 1rem;
  border-radius: var(--border-radius);
  margin-bottom: 0.5rem;
  box-shadow: var(--shadow);
  display: flex;
  justify-content: space-between;
  align-items: center;
}

.todo-content {
  flex: 1;
  display: flex;
  align-items: center;
  gap: 0.75rem;
}

.todo-content input[type="checkbox"] {
  width: 1.25rem;
  height: 1.25rem;
  cursor: pointer;
}

.completed {
  text-decoration: line-through;
  color: var(--gray-400);
}

.delete-button {
  background: none;
  border: none;
  font-size: 1.5rem;
  cursor: pointer;
  color: var(--gray-400);
  padding: 0 0.5rem;
}

.todo-text-container {
  flex: 1;
}

.due-date {
  color: var(--gray-400);
  font-size: 0.875rem;
}

.error {
  color: var(--danger);
  font-size: 0.875rem;
}

h2 {
  font-size: 1.25rem;
  margin-bottom: 1rem;
  color: var(--gray-800);
}

.completed-todos {
  margin-top: 2rem;
}
```

## Running the App
```bash
npm start
```

Visit http://localhost:3000 to see your todo app!

## Features
- ✅ Add todos with text, priority, and due date
- ✅ Mark todos as complete/incomplete
- ✅ Delete todos
- ✅ Priority management (low/medium/high)
- ✅ Due date tracking
- ✅ Persistent storage (localStorage)
- ✅ TypeScript type safety
- ✅ Responsive design
- ✅ Keyboard accessible
- ✅ Complete/incomplete separation
- ✅ Visual priority indicators

## Key Best Practices Demonstrated
1. **Component-first architecture**: Each component has a single responsibility
2. **Custom hooks**: Extract reusable logic into useTodos hook
3. **Type safety**: Full TypeScript implementation with interfaces
4. **State management**: Local state with localStorage persistence
5. **Accessibility**: Proper ARIA labels and keyboard navigation
6. **UX patterns**: Visual feedback, form validation, priority colors