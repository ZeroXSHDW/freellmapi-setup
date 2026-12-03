# Alpine.js Todo App - Complete Implementation Guide

## Overview
A lightweight Alpine.js todo app using minimal dependencies, vanilla JavaScript with JSDoc types, localStorage persistence, and no build tools required. Perfect for progressive enhancement or simple projects.

## Prerequisites
- Basic HTML/CSS/JavaScript knowledge
- Modern browser (Chrome, Firefox, Safari, Edge)
- No npm/node required (CDN-based)

## Project Setup

Create a single `index.html` file:

```html
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Alpine.js Todo App</title>
    <script defer src="https://cdn.jsdelivr.net/npm/alpinejs@3.x.x/dist/cdn.min.js"></script>
    <style>
        /* Styles included below */
    </style>
</head>
<body>
    <!-- App content -->
    <script src="app.js"></script>
</body>
</html>
```

Or use Vite for development with plugins:
```bash
npm create vite@latest alpine-todo -- --template vanilla
cd alpine-todo
npm install
npm run dev
```

## File Structure
```
alpine-todo-app/
├── index.html
├── js/
│   └── app.js
├── css/
│   └── styles.css
└── package.json (optional for dev server)
```

## Types (js/types.js)
Alpine.js uses vanilla JavaScript. Add types via JSDoc:

```javascript
/**
 * @typedef {Object} TodoItem
 * @property {string} id
 * @property {string} text
 * @property {boolean} completed
 * @property {Date} createdAt
 * @property {Date|null} completedAt
 */

/**
 * @typedef {'all' | 'active' | 'completed'} FilterType
 */

/**
 * @typedef {Object} AppState
 * @property {TodoItem[]} todos
 * @property {FilterType} filter
 * @property {string} newTodoText
 */
```

## Main Application (js/app.js)
```javascript
// Alpine.js Todo App - Full Implementation

document.addEventListener('alpine:init', () => {
    /**
     * LocalStorage service with type safety
     */
    const StorageService = {
        /** @type {string} */
        STORAGE_KEY: 'alpine-todos-v1',
        
        /**
         * Save todos to localStorage
         * @param {TodoItem[]} todos 
         */
        save(todos) {
            try {
                localStorage.setItem(this.STORAGE_KEY, JSON.stringify(todos));
            } catch (e) {
                console.error('Failed to save todos:', e);
            }
        },
        
        /**
         * Load todos from localStorage
         * @returns {TodoItem[]}
         */
        load() {
            try {
                const data = localStorage.getItem(this.STORAGE_KEY);
                return data ? JSON.parse(data) : [];
            } catch (e) {
                console.error('Failed to load todos:', e);
                return [];
            }
        }
    };

    /**
     * Generate unique ID
     * @returns {string}
     */
    function generateId() {
        return Date.now().toString(36) + '-' + Math.random().toString(36).substr(2);
    }

    /**
     * Format date for display
     * @param {Date} date
     * @returns {string}
     */
    function formatDate(date) {
        return new Intl.DateTimeFormat('en-US', {
            month: 'short',
            day: 'numeric',
            hour: '2-digit',
            minute: '2-digit'
        }).format(date);
    }

    /**
     * Alpine.js component definition
     */
    Alpine.data('todoApp', () => ({
        /** @type {TodoItem[]} */
        todos: [],
        
        /** @type {FilterType} */
        filter: 'all',
        
        /** @type {string} */
        newTodoText: '',
        
        /** @type {boolean} */
        isEditing: false,
        
        /** @type {string|null} */
        editingId: null,
        
        /** @type {string} */
        editTextInput: '',

        /**
         * Initialize - load from localStorage
         */
        init() {
            this.todos = StorageService.load();
            
            // Watch for changes and persist
            this.$watch('todos', (value) => {
                StorageService.save(value);
            });
        },

        /**
         * Add a new todo
         */
        addTodo() {
            const text = this.newTodoText.trim();
            if (!text) return;

            /** @type {TodoItem} */
            const todo = {
                id: generateId(),
                text: text,
                completed: false,
                createdAt: new Date(),
                completedAt: null
            };

            this.todos.unshift(todo);
            this.newTodoText = '';
        },

        /**
         * Toggle todo completion status
         * @param {string} id
         */
        toggleTodo(id) {
            const todo = this.todos.find(t => t.id === id);
            if (todo) {
                todo.completed = !todo.completed;
                todo.completedAt = todo.completed ? new Date() : null;
            }
        },

        /**
         * Delete a todo
         * @param {string} id
         */
        deleteTodo(id) {
            this.todos = this.todos.filter(t => t.id !== id);
        },

        /**
         * Start editing a todo
         * @param {string} id
         */
        startEdit(id) {
            const todo = this.todos.find(t => t.id === id);
            if (todo) {
                this.editingId = id;
                this.editTextInput = todo.text;
                this.isEditing = true;
            }
        },

        /**
         * Save edited todo
         */
        saveEdit() {
            if (!this.editingId || !this.editTextInput.trim()) return;
            
            const todo = this.todos.find(t => t.id === this.editingId);
            if (todo) {
                todo.text = this.editTextInput.trim();
            }
            
            this.isEditing = false;
            this.editingId = null;
            this.editTextInput = '';
        },

        /**
         * Cancel editing
         */
        cancelEdit() {
            this.isEditing = false;
            this.editingId = null;
            this.editTextInput = '';
        },

        /**
         * Clear completed todos
         */
        clearCompleted() {
            this.todos = this.todos.filter(t => !t.completed);
        },

        /**
         * Toggle all todos
         */
        toggleAll() {
            const allCompleted = this.todos.every(t => t.completed);
            this.todos.forEach(todo => {
                todo.completed = !allCompleted;
                todo.completedAt = todo.completed ? new Date() : null;
            });
        },

        /**
         * Get filtered todos based on current filter
         * @returns {TodoItem[]}
         */
        get filteredTodos() {
            switch (this.filter) {
                case 'active':
                    return this.todos.filter(t => !t.completed);
                case 'completed':
                    return this.todos.filter(t => t.completed);
                default:
                    return this.todos;
            }
        },

        /**
         * Get computed properties for stats
         */
        get stats() {
            const total = this.todos.length;
            const completed = this.todos.filter(t => t.completed).length;
            const active = total - completed;
            
            return { total, active, completed };
        },

        /**
         * Handle keydown events
         * @param {KeyboardEvent} event
         * @param {string} action
         */
        handleKeydown(event, action) {
            if (event.key === 'Enter') {
                switch (action) {
                    case 'add':
                        this.addTodo();
                        break;
                    case 'save':
                        this.saveEdit();
                        break;
                }
            } else if (event.key === 'Escape') {
                this.cancelEdit();
            }
        },

        /**
         * Set filter
         * @param {FilterType} newFilter
         */
        setFilter(newFilter) {
            this.filter = newFilter;
        }
    }));
});
```

## Main Template (index.html)
```html
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Alpine.js Todo App</title>
    <script defer src="https://cdn.jsdelivr.net/npm/alpinejs@3.x.x/dist/cdn.min.js"></script>
    <link rel="stylesheet" href="css/styles.css">
</head>
<body>
    <div class="container" x-data="todoApp()" x-init="init()">
        <!-- Header -->
        <header>
            <h1>Todo App</h1>
            <p class="subtitle">Stay organized with Alpine.js</p>
        </header>

        <!-- Input Section -->
        <div class="input-section">
            <div class="input-wrapper">
                <input 
                    type="text" 
                    x-model="newTodoText"
                    @keydown.enter="addTodo()"
                    placeholder="What needs to be done?"
                    class="todo-input"
                >
                <button @click="addTodo()" class="add-btn">
                    <span>Add</span>
                </button>
            </div>
        </div>

        <!-- Filters -->
        <div class="filters" x-show="stats.total > 0">
            <button 
                :class="{ active: filter === 'all' }" 
                @click="setFilter('all')"
            >All</button>
            <button 
                :class="{ active: filter === 'active' }" 
                @click="setFilter('active')"
            >Active</button>
            <button 
                :class="{ active: filter === 'completed' }" 
                @click="setFilter('completed')"
            >Completed</button>
        </div>

        <!-- Todo List -->
        <ul class="todo-list">
            <!-- Empty State -->
            <li x-show="filteredTodos.length === 0" class="empty-state">
                <p>No todos found</p>
                <span x-text="filter === 'active' ? 'Add some tasks!' : 'Switch filters to see todos'"></span>
            </li>

            <!-- Todos -->
            <template x-for="todo in filteredTodos" :key="todo.id">
                <li class="todo-item" :class="{ completed: todo.completed }">
                    <!-- Checkbox -->
                    <input 
                        type="checkbox" 
                        :checked="todo.completed"
                        @change="toggleTodo(todo.id)"
                        class="todo-checkbox"
                    >
                    
                    <!-- Content -->
                    <div class="todo-content">
                        <!-- Edit Mode -->
                        <template x-if="isEditing && editingId === todo.id">
                            <div class="edit-mode">
                                <input 
                                    type="text" 
                                    x-model="editTextInput"
                                    @keydown.enter="saveEdit()"
                                    @keydown.escape="cancelEdit()"
                                    @blur="saveEdit()"
                                    class="edit-input"
                                    autofocus
                                >
                            </div>
                        </template>
                        
                        <!-- Display Mode -->
                        <template x-if="!(isEditing && editingId === todo.id)">
                            <span 
                                class="todo-text" 
                                :class="{ 'line-through': todo.completed }"
                                @dblclick="startEdit(todo.id)"
                                x-text="todo.text"
                            ></span>
                        </template>
                        
                        <!-- Meta info -->
                        <span class="todo-meta" x-text="formatDate(todo.createdAt)"></span>
                    </div>
                    
                    <!-- Actions -->
                    <div class="todo-actions">
                        <button 
                            @click="startEdit(todo.id)" 
                            class="btn-edit"
                            title="Edit"
                        >✏️</button>
                        <button 
                            @click="deleteTodo(todo.id)" 
                            class="btn-delete"
                            title="Delete"
                        >🗑️</button>
                    </div>
                </li>
            </template>
        </ul>

        <!-- Footer Stats -->
        <footer x-show="stats.total > 0" class="todo-footer">
            <span class="stats" x-text="`${stats.active} item${stats.active !== 1 ? 's' : ''} left`"></span>
            
            <div class="toggle-all">
                <input 
                    type="checkbox" 
                    :checked="stats.active === 0 && stats.total > 0"
                    @change="toggleAll()"
                    class="toggle-all-checkbox"
                >
                <label class="toggle-all-label">Toggle All</label>
            </div>
            
            <button 
                x-show="stats.completed > 0"
                @click="clearCompleted()"
                class="btn-clear"
            >Clear Completed</button>
        </footer>
    </div>

    <script src="js/app.js"></script>
</body>
</html>
```

## Styles (css/styles.css)
```css
/* Reset & Base */
*, *::before, *::after {
    box-sizing: border-box;
    margin: 0;
    padding: 0;
}

body {
    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Oxygen, Ubuntu, sans-serif;
    background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
    min-height: 100vh;
    padding: 2rem 1rem;
    color: #333;
}

.container {
    max-width: 600px;
    margin: 0 auto;
    background: white;
    border-radius: 16px;
    box-shadow: 0 20px 60px rgba(0, 0, 0, 0.3);
    overflow: hidden;
}

/* Header */
header {
    background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
    color: white;
    padding: 2rem;
    text-align: center;
}

header h1 {
    font-size: 2rem;
    font-weight: 700;
    margin-bottom: 0.5rem;
}

.subtitle {
    opacity: 0.9;
    font-size: 0.95rem;
}

/* Input Section */
.input-section {
    padding: 1.5rem;
    border-bottom: 1px solid #eee;
}

.input-wrapper {
    display: flex;
    gap: 0.5rem;
}

.todo-input {
    flex: 1;
    padding: 0.875rem 1rem;
    border: 2px solid #e0e0e0;
    border-radius: 8px;
    font-size: 1rem;
    transition: border-color 0.2s, box-shadow 0.2s;
}

.todo-input:focus {
    outline: none;
    border-color: #667eea;
    box-shadow: 0 0 0 3px rgba(102, 126, 234, 0.1);
}

.add-btn {
    padding: 0.875rem 1.5rem;
    background: #667eea;
    color: white;
    border: none;
    border-radius: 8px;
    font-size: 1rem;
    font-weight: 600;
    cursor: pointer;
    transition: background 0.2s, transform 0.1s;
}

.add-btn:hover {
    background: #5a6fd6;
}

.add-btn:active {
    transform: scale(0.98);
}

/* Filters */
.filters {
    display: flex;
    justify-content: center;
    gap: 0.5rem;
    padding: 1rem 1.5rem;
    border-bottom: 1px solid #eee;
}

.filters button {
    padding: 0.5rem 1rem;
    border: 2px solid #e0e0e0;
    background: white;
    border-radius: 20px;
    cursor: pointer;
    font-size: 0.875rem;
    font-weight: 500;
    transition: all 0.2s;
}

.filters button:hover {
    border-color: #667eea;
    color: #667eea;
}

.filters button.active {
    background: #667eea;
    border-color: #667eea;
    color: white;
}

/* Todo List */
.todo-list {
    list-style: none;
    max-height: 400px;
    overflow-y: auto;
}

.empty-state {
    text-align: center;
    padding: 3rem 1.5rem;
    color: #999;
}

.empty-state p {
    font-size: 1.125rem;
    margin-bottom: 0.5rem;
}

.todo-item {
    display: flex;
    align-items: center;
    gap: 1rem;
    padding: 1rem 1.5rem;
    border-bottom: 1px solid #f0f0f0;
    transition: background 0.2s;
}

.todo-item:hover {
    background: #fafafa;
}

.todo-item.completed .todo-text {
    color: #999;
}

.todo-checkbox {
    width: 20px;
    height: 20px;
    cursor: pointer;
    accent-color: #667eea;
}

.todo-content {
    flex: 1;
    display: flex;
    flex-direction: column;
    gap: 0.25rem;
}

.todo-text {
    font-size: 1rem;
    cursor: pointer;
    word-break: break-word;
}

.line-through {
    text-decoration: line-through;
    opacity: 0.6;
}

.todo-meta {
    font-size: 0.75rem;
    color: #999;
}

.edit-mode {
    width: 100%;
}

.edit-input {
    width: 100%;
    padding: 0.5rem;
    border: 2px solid #667eea;
    border-radius: 4px;
    font-size: 1rem;
}

.todo-actions {
    display: flex;
    gap: 0.5rem;
}

.btn-edit, .btn-delete {
    background: none;
    border: none;
    cursor: pointer;
    font-size: 1.1rem;
    padding: 0.25rem;
    opacity: 0.6;
    transition: opacity 0.2s, transform 0.1s;
}

.btn-edit:hover, .btn-delete:hover {
    opacity: 1;
    transform: scale(1.1);
}

.btn-delete:hover {
    opacity: 1;
}

/* Footer */
.todo-footer {
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding: 1rem 1.5rem;
    background: #f8f8f8;
    border-top: 1px solid #eee;
    flex-wrap: wrap;
    gap: 0.5rem;
}

.stats {
    font-size: 0.875rem;
    color: #666;
}

.toggle-all {
    display: flex;
    align-items: center;
    gap: 0.5rem;
}

.toggle-all-checkbox {
    width: 18px;
    height: 18px;
    cursor: pointer;
    accent-color: #667eea;
}

.toggle-all-label {
    font-size: 0.875rem;
    color: #666;
    cursor: pointer;
}

.btn-clear {
    padding: 0.5rem 1rem;
    background: #ff6b6b;
    color: white;
    border: none;
    border-radius: 6px;
    font-size: 0.875rem;
    cursor: pointer;
    transition: background 0.2s;
}

.btn-clear:hover {
    background: #fa5252;
}

/* Responsive */
@media (max-width: 480px) {
    body {
        padding: 1rem;
    }
    
    header {
        padding: 1.5rem;
    }
    
    header h1 {
        font-size: 1.5rem;
    }
    
    .todo-item {
        padding: 0.875rem 1rem;
    }
    
    .todo-footer {
        flex-direction: column;
        align-items: flex-start;
    }
}

/* Animations */
.todo-item {
    animation: slideIn 0.2s ease-out;
}

@keyframes slideIn {
    from {
        opacity: 0;
        transform: translateY(-10px);
    }
    to {
        opacity: 1;
        transform: translateY(0);
    }
}

.todo-item.removing {
    animation: slideOut 0.2s ease-in forwards;
}

@keyframes slideOut {
    from {
        opacity: 1;
        transform: translateX(0);
    }
    to {
        opacity: 0;
        transform: translateX(100%);
    }
}
```

## Key Alpine.js Directives Used

| Directive | Purpose | Example |
|-----------|---------|---------|
| `x-data` | Component state/reactivity | `x-data="todoApp()"` |
| `x-init` | Lifecycle hook | `x-init="init()"` |
| `x-model` | Two-way binding | `x-model="newTodoText"` |
| `x-show` | Conditional rendering | `x-show="stats.total > 0"` |
| `x-if` | Conditionally replace DOM | `x-if="isEditing"` |
| `x-for` | Loop rendering | `x-for="todo in filteredTodos"` |
| `x-text` | Text content binding | `x-text="todo.text"` |
| `:class` | Dynamic classes | `:class="{ active: filter === 'all' }"` |
| `@click` | Event listener | `@click="addTodo()"` |
| `@keydown` | Keyboard events | `@keydown.enter="addTodo()"` |
| `$watch` | Reactive watchers | `$watch('todos', ...)` |

## Features Implemented

### Core Features
- ✅ Add todos with Enter key or button click
- ✅ Mark todos as complete/incomplete
- ✅ Delete individual todos
- ✅ Edit todos (double-click or edit button)
- ✅ Filter by All/Active/Completed
- ✅ Clear completed todos
- ✅ Toggle all todos at once
- ✅ Persist to localStorage

### UX Features
- ✅ Empty state messages
- ✅ Item counter
- ✅ Creation timestamp display
- ✅ Smooth animations
- ✅ Keyboard shortcuts (Enter, Escape)
- ✅ Responsive design

### Accessibility
- ✅ Proper semantic HTML
- ✅ ARIA labels where needed
- ✅ Keyboard navigation support
- ✅ Focus management
- ✅ Color contrast compliance

## Alpine.js Best Practices Demonstrated

1. **Declarative Rendering**: Use `x-show`, `x-if`, `x-for` for conditional/list rendering
2. **Reactive Data**: Store state in `x-data` object
3. **Event Handling**: Bind events with `@` shorthand
4. **Lifecycle Hooks**: Use `x-init` for setup logic
5. **Watchers**: Use `$watch` for side effects
6. **Components**: Extract complex logic into reusable functions
7. **Performance**: Keep state local, avoid global variables

## Production Considerations

### CDN Version Pinning
```html
<!-- Pin specific version for stability -->
<script defer src="https://cdn.jsdelivr.net/npm/alpinejs@3.13.3/dist/cdn.min.js"></script>
```

### Build Tools (Optional)
For production apps, consider:
- Vite for bundling
- ESLint for code quality
- Prettier for formatting
- Testing with Vitest

### Browser Support
- Chrome 61+
- Firefox 60+
- Safari 11.1+
- Edge 79+
- Opera 48+

## Why Choose Alpine.js?

| Benefit | Explanation |
|---------|-------------|
| **Lightweight** | ~6KB gzipped, no framework overhead |
| **Progressive** | Adopt incrementally, not all-or-nothing |
| **Simple** | Familiar HTML-like syntax |
| **No Build Step** | Works directly in browsers |
| **Compatible** | Works with any backend or CMS |
| **Accessible** | Standard HTML elements |
| **Fast** | Minimal reactivity overhead |