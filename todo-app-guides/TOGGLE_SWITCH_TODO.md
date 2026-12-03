# Toggle Switch Todo App - Minimal Implementation

## Overview
A dead-simple todo app using vanilla HTML, CSS, and JavaScript with toggle switch interaction pattern.

## Single HTML File Implementation
```html
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Todo App</title>
    <style>
        * {
            box-sizing: border-box;
            margin: 0;
            padding: 0;
        }
        
        :root {
            --primary: #3b82f6;
            --success: #10b981;
            --danger: #ef4444;
            --warning: #f59e0b;
        }
        
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
            line-height: 1.6;
            color: #1f2937;
            background: #f9fafb;
            padding: 20px;
            max-width: 600px;
            margin: 0 auto;
        }
        
        .header {
            text-align: center;
            margin-bottom: 2rem;
        }
        
        .todo-form {
            display: flex;
            gap: 8px;
            margin-bottom: 1.5rem;
        }
        
        #todo-input {
            flex: 1;
            padding: 12px;
            border: 1px solid #e5e7eb;
            border-radius: 8px;
            font-size: 16px;
            outline: none;
            transition: border-color 0.2s;
        }
        
        #todo-input:focus {
            border-color: var(--primary);
            box-shadow: 0 0 0 3px rgba(59, 130, 246, 0.1);
        }
        
        #add-btn {
            padding: 0 24px;
            background: var(--primary);
            color: white;
            border: none;
            border-radius: 8px;
            cursor: pointer;
            font-size: 16px;
            transition: background 0.2s;
        }
        
        #add-btn:hover {
            background: #2563eb;
        }
        
        .todos {
            display: flex;
            flex-direction: column;
            gap: 8px;
        }
        
        .todo-item {
            display: flex;
            align-items: center;
            gap: 12px;
            padding: 12px 16px;
            background: white;
            border-radius: 8px;
            box-shadow: 0 1px 3px rgba(0,0,0,0.1);
            transition: all 0.2s;
        }
        
        .todo-item.completed {
            opacity: 0.7;
        }
        
        .todo-item.completed .todo-text {
            text-decoration: line-through;
            color: #6b7280;
        }
        
        .todo-item:hover {
            box-shadow: 0 2px 8px rgba(0,0,0,0.15);
        }
        
        .todo-toggle {
            appearance: none;
            width: 40px;
            height: 20px;
            background: #e5e7eb;
            border-radius: 20px;
            position: relative;
            cursor: pointer;
            transition: background 0.2s;
        }
        
        .todo-toggle:checked {
            background: var(--success);
        }
        
        .todo-toggle::before {
            content: '';
            position: absolute;
            top: 2px;
            left: 2px;
            width: 16px;
            height: 16px;
            background: white;
            border-radius: 50%;
            transition: transform 0.2s;
        }
        
        .todo-toggle:checked::before {
            transform: translateX(20px);
        }
        
        .todo-text {
            flex: 1;
            font-size: 16px;
        }
        
        .delete-btn {
            background: none;
            border: none;
            color: #ef4444;
            cursor: pointer;
            font-size: 20px;
            opacity: 0;
            transition: opacity 0.2s;
        }
        
        .todo-item:hover .delete-btn {
            opacity: 1;
        }
        
        .stats {
            display: flex;
            justify-content: space-between;
            margin-top: 1rem;
            color: #6b7280;
            font-size: 14px;
        }
    </style>
</head>
<body>
    <div class="header">
        <h1>📝 Todo App</h1>
        <p>Simple toggle todo list</p>
    </div>
    
    <div class="todo-form">
        <input type="text" id="todo-input" placeholder="What needs to be done?" />
        <button id="add-btn">Add</button>
    </div>
    
    <div class="stats">
        <span id="active-count">0 active</span>
        <span id="completed-count">0 completed</span>
    </div>
    
    <div class="todos" id="todos-container"></div>
    
    <script>
        class TodoApp {
            constructor() {
                this.todos = this.loadFromStorage();
                this.input = document.getElementById('todo-input');
                this.addBtn = document.getElementById('add-btn');
                this.container = document.getElementById('todos-container');
                this.activeCount = document.getElementById('active-count');
                this.completedCount = document.getElementById('completed-count');
                
                this.init();
            }
            
            init() {
                this.addBtn.addEventListener('click', () => this.addTodo());
                this.input.addEventListener('keypress', (e) => {
                    if (e.key === 'Enter') this.addTodo();
                });
                this.render();
            }
            
            addTodo() {
                const text = this.input.value.trim();
                if (!text) return;
                
                const todo = {
                    id: Date.now(),
                    text,
                    completed: false,
                    createdAt: new Date().toISOString()
                };
                
                this.todos.unshift(todo);
                this.saveToStorage();
                this.input.value = '';
                this.render();
            }
            
            toggleTodo(id) {
                this.todos = this.todos.map(todo => 
                    todo.id === id ? { ...todo, completed: !todo.completed } : todo
                );
                this.saveToStorage();
                this.render();
            }
            
            deleteTodo(id) {
                this.todos = this.todos.filter(todo => todo.id !== id);
                this.saveToStorage();
                this.render();
            }
            
            render() {
                this.container.innerHTML = this.todos.map(todo => `
                    <div class="todo-item ${todo.completed ? 'completed' : ''}">
                        <input 
                            type="checkbox" 
                            class="todo-toggle"
                            ${todo.completed ? 'checked' : ''}
                            data-id="${todo.id}"
                        />
                        <span class="todo-text">${todo.text}</span>
                        <button class="delete-btn" data-id="${todo.id}">×</button>
                    </div>
                `).join('');
                
                // Add event listeners
                this.container.querySelectorAll('.todo-toggle').forEach(toggle => {
                    toggle.addEventListener('change', () => {
                        this.toggleTodo(parseInt(toggle.dataset.id));
                    });
                });
                
                this.container.querySelectorAll('.delete-btn').forEach(btn => {
                    btn.addEventListener('click', () => {
                        this.deleteTodo(parseInt(btn.dataset.id));
                    });
                });
                
                // Update stats
                const active = this.todos.filter(t => !t.completed).length;
                const completed = this.todos.filter(t => t.completed).length;
                this.activeCount.textContent = `${active} ${active !== 1 ? 'items' : 'item'} ${active !== 1 ? 'left' : 'left'}`;
                this.completedCount.textContent = `${completed} completed`;
            }
            
            loadFromStorage() {
                const stored = localStorage.getItem('todos');
                return stored ? JSON.parse(stored) : [];
            }
            
            saveToStorage() {
                localStorage.setItem('todos', JSON.stringify(this.todos));
            }
        }
        
        // Initialize app when DOM loads
        document.addEventListener('DOMContentLoaded', () => {
            new TodoApp();
        });
    </script>
</body>
</html>
```

## Running the Toggle Todo App
Simply save the above as `index.html` and open in any browser. No server required!

## Features
- ✅ Add todos with text
- ✅ Toggle switch for completion (modern UI pattern)
- ✅ Delete todos
- ✅ Persistent storage (localStorage)
- ✅ Active/completed item counts
- ✅ Hover animations
- ✅ Keyboard support (Enter to add)
- ✅ Mobile responsive
- ✅ Zero dependencies (pure vanilla JS)
- ✅ Dark mode ready (with CSS variables)

## Key Toggle Switch Features
1. **Custom styled checkbox** - Modern iOS-style toggle
2. **Animated transition** - Smooth slide animation
3. **Color change** - Green when completed, gray when active
4. **Visual feedback** - Hover states and transitions

## Usage
- Click the toggle to mark complete/incomplete
- Hover over items to see delete button
- Press Enter or click Add to create new todos
- All data persists in browser localStorage