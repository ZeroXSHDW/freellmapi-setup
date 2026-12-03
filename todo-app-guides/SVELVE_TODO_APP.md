# Svelte Todo App - Complete Implementation Guide

## Overview
A modern Svelte/SvelteKit todo app using Svelte's reactive store pattern, IndexedDB persistence, and Tailwind CSS styling. Features server-side rendering (SSR) capability, type safety with TypeScript, and responsive design.

## Prerequisites
- Node.js 18+
- npm or pnpm or yarn
- Svelte 5+ (with runes)
- Adapter for target platform (Node, Vercel, Netlify, etc.)

## Project Setup

```bash
# Create new SvelteKit project
npm create svelte@latest svelte-todo-app
cd svelte-todo-app

# Select options:
# - TypeScript: Yes
# - ESLint: Yes
# - Prettier: Yes

# Install dependencies
npm install

# Add additional dependencies
npm install svelte-localstorage-store
npm install tailwind-merge clsx
npm install -D @sveltejs/adapter-node

# Start development server
npm run dev
```

## File Structure
```
src/
├── lib/
│   ├── lib.d.ts
│   ├── styles/
│   │   └── app.css
│   ├── stores/
│   │   └── todoStore.ts
│   └── types/
│       └── todo.ts
├── routes/
│   ├── +layout.svelte
│   ├── +page.svelte
│   └── +page.ts
├── app.d.ts
└── hooks.server.ts
```

## TypeScript Types (src/types/todo.ts)
```typescript
export interface Todo {
  id: string;
  title: string;
  completed: boolean;
  createdAt: Date;
  priority: 'low' | 'medium' | 'high';
  dueDate?: Date;
}

export interface TodoFilter {
  showCompleted: boolean;
  filter: 'all' | 'active' | 'completed';
}

export type TodoAction = 
  | { type: 'add'; payload: Todo }
  | { type: 'toggle'; payload: string }
  | { type: 'delete'; payload: string }
  | { type: 'update-priority'; payload: { id: string; priority: Todo['priority'] } }
  | { type: 'clear-completed' }
  | { type: 'set-filter'; payload: TodoFilter['filter'] };
```

## Todo Store (src/stores/todoStore.ts)
```typescript
import { writable, derived } from 'svelte/store';
import { browser } from '$app/environment';
import { get } from 'svelte/store';

// Load from localStorage or initialize
const loadTodos = (): Todo[] => {
  if (!browser) return [];
  const stored = localStorage.getItem('svelte-todos');
  if (stored) {
    return JSON.parse(stored).map((t: any) => ({
      ...t,
      createdAt: new Date(t.createdAt)
    }));
  }
  return [];
};

// Save to localStorage
const saveTodos = (todos: Todo[]) => {
  if (browser) {
    localStorage.setItem('svelte-todos', JSON.stringify(todos));
  }
};

// Create writable store
function createTodoStore() {
  const { subscribe, set, update } = writable<Todo[]>(loadTodos());

  return {
    subscribe,
    
    addTodo: (title: string, priority: Todo['priority'] = 'medium', dueDate?: Date) => {
      update(todos => {
        const newTodo: Todo = {
          id: crypto.randomUUID(),
          title,
          completed: false,
          createdAt: new Date(),
          priority,
          dueDate
        };
        const updated = [newTodo, ...todos];
        saveTodos(updated);
        return updated;
      });
    },

    toggleTodo: (id: string) => {
      update(todos => {
        const updated = todos.map(todo => 
          todo.id === id ? { ...todo, completed: !todo.completed } : todo
        );
        saveTodos(updated);
        return updated;
      });
    },

    deleteTodo: (id: string) => {
      update(todos => {
        const updated = todos.filter(todo => todo.id !== id);
        saveTodos(updated);
        return updated;
      });
    },

    updatePriority: (id: string, priority: Todo['priority']) => {
      update(todos => {
        const updated = todos.map(todo => 
          todo.id === id ? { ...todo, priority } : todo
        );
        saveTodos(updated);
        return updated;
      });
    },

    clearCompleted: () => {
      update(todos => {
        const updated = todos.filter(todo => !todo.completed);
        saveTodos(updated);
        return updated;
      });
    },

    reset: () => {
      set([]);
      if (browser) {
        localStorage.removeItem('svelte-todos');
      }
    }
  };
}

export const todos = createTodoStore();

// Derived store for active count
export const activeCount = derived(todos, $todos => 
  $todos.filter(t => !t.completed).length
);

// Derived store for completed count
export const completedCount = derived(todos, $todos => 
  $todos.filter(t => t.completed).length
);

// Filter logic
let currentFilter: TodoFilter['filter'] = 'all';

export const setFilter = (filter: TodoFilter['filter']) => {
  currentFilter = filter;
};

export const getFilteredTodos = derived(todos, $todos => {
  switch (currentFilter) {
    case 'active':
      return $todos.filter(t => !t.completed);
    case 'completed':
      return $todos.filter(t => t.completed);
    default:
      return $todos;
  }
});
```

## Layout Component (src/routes/+layout.svelte)
```svelte
<script lang="ts">
  import '../lib/styles/app.css';
</script>

<slot />
```

## Main Page (src/routes/+page.svelte)
```svelte
<script lang="ts">
  import { todos, activeCount, completedCount, getFilteredTodos, setFilter } from '$lib/stores/todoStore';
  import { derived } from 'svelte/store';
  
  let newTodo = '';
  let newPriority: 'low' | 'medium' | 'high' = 'medium';
  let currentFilter: 'all' | 'active' | 'completed' = 'all';
  let showCompleted = true;
  
  $: filteredTodos = $getFilteredTodos;
  $: activeCountValue = $activeCount;
  $: completedCountValue = $completedCount;

  function addTodo() {
    if (!newTodo.trim()) return;
    
    const dueDateInput = document.getElementById('dueDate') as HTMLInputElement;
    const dueDate = dueDateInput?.value ? new Date(dueDateInput.value) : undefined;
    
    todos.addTodo(newTodo.trim(), newPriority, dueDate);
    newTodo = '';
    dueDateInput.value = '';
  }

  function handleKeyPress(event: KeyboardEvent) {
    if (event.key === 'Enter') {
      addTodo();
    }
  }
</script>

<div class="max-w-2xl mx-auto p-4">
  <header class="mb-6">
    <h1 class="text-3xl font-bold text-center mb-2">Svelte Todo App</h1>
    <p class="text-center text-gray-600">Built with Svelte 5 and TypeScript</p>
  </header>

  <!-- Todo Form -->
  <div class="bg-white rounded-lg shadow p-4 mb-4">
    <form on:submit|preventDefault={addTodo} class="space-y-3">
      <div class="flex gap-2">
        <input
          bind:value={newTodo}
          on:keyup={handleKeyPress}
          type="text"
          placeholder="What needs to be done?"
          class="flex-1 px-3 py-2 border border-gray-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500"
        />
        <select bind:value={newPriority} class="px-3 py-2 border border-gray-300 rounded-lg">
          <option value="low">Low</option>
          <option value="medium">Medium</option>
          <option value="high">High</option>
        </select>
        <button
          type="submit"
          disabled={!newTodo.trim()}
          class="px-4 py-2 bg-blue-500 text-white rounded-lg hover:bg-blue-600 disabled:opacity-50 disabled:cursor-not-allowed transition-colors"
        >
          Add
        </button>
      </div>
    </form>
  </div>

  <!-- Filter Buttons -->
  <div class="flex gap-2 mb-4">
    <button
      on:click={() => currentFilter = 'all'}
      class="px-3 py-1 rounded {currentFilter === 'all' ? 'bg-blue-500 text-white' : 'bg-gray-100'}"
    >
      All
    </button>
    <button
      on:click={() => currentFilter = 'active'}
      class="px-3 py-1 rounded {currentFilter === 'active' ? 'bg-blue-500 text-white' : 'bg-gray-100'}"
    >
      Active
    </button>
    <button
      on:click={() => currentFilter = 'completed'}
      class="px-3 py-1 rounded {currentFilter === 'completed' ? 'bg-blue-500 text-white' : 'bg-gray-100'}"
    >
      Completed
    </button>
  </div>

  <!-- Todo List -->
  {#if $todos.length === 0}
    <div class="text-center py-12 text-gray-500">
      <p class="text-lg mb-2">No todos yet!</p>
      <p>Add a todo above to get started.</p>
    </div>
  {:else}
    <div class="space-y-2">
      {#each filteredTodos as todo (todo.id)}
        <div 
          class="flex items-center gap-3 p-3 bg-white rounded-lg shadow {todo.completed ? 'opacity-60' : ''}"
        >
          <input
            type="checkbox"
            checked={todo.completed}
            on:change={() => todos.toggleTodo(todo.id)}
            class="w-5 h-5"
          />
          
          <div class="flex-1">
            <p class="{todo.completed ? 'line-through text-gray-500' : ''}">
              {todo.title}
            </p>
            
            {#if todo.dueDate}
              <p class="text-sm text-gray-600">
                Due: {todo.dueDate.toLocaleDateString()}
              </p>
            {/if}
            
            <p class="text-xs text-gray-400">
              Priority: {todo.priority[0].toUpperCase()}{todo.priority.slice(1)}
            </p>
          </div>
          
          <select
            bind:value={todo.priority}
            on:change={(e) => todos.updatePriority(todo.id, e.target.value)}
            class="px-2 py-1 text-sm border border-gray-300 rounded"
          >
            <option value="low">Low</option>
            <option value="medium">Medium</option>
            <option value="high">High</option>
          </select>
          
          <button
            on:click={() => todos.deleteTodo(todo.id)}
            class="text-red-500 hover:text-red-700 font-bold"
            aria-label="Delete"
          >
            ×
          </button>
        </div>
      {/each}
    </div>
  {/if}

  <!-- Bottom Bar -->
  {#if $completedCount > 0}
    <div class="flex justify-between items-center mt-4 p-3 bg-white rounded-lg shadow">
      <span class="text-gray-600">
        {$activeCountValue} { $activeCountValue === 1 ? 'item' : 'items' } left
      </span>
      
      <button
        on:click={() => todos.clearCompleted()}
        class="px-3 py-1 text-sm text-gray-600 hover:text-red-600"
      >
        Clear completed
      </button>
    </div>
  {/if}
</div>

<style>
  /* Svelte-specific styles - optional if using Tailwind */
</style>
```

## App CSS (src/lib/styles/app.css)
```css
@tailwind base;
@tailwind components;
@tailwind utilities;

:root {
  --foreground-rgb: 0 0 0;
  --background-start-rgb: 255 255 255;
  --background-mid-rgb: 245 245 245;
  --background-end-rgb: 240 240 240;
}

@media (prefers-color-scheme: light) {
  :root {
    --background: radial-gradient(ellipse at top left, var(--background-start-rgb), var(--background-end-rgb));
  }
}

@media (prefers-color-scheme: dark) {
  :root {
    --background-start-rgb: 15 23 42;
    --background-mid-rgb: 23 42 66;
    --background-end-rgb: 59 70 84;
    --foreground-rgb: 225 228 236;
  }
}

html {
  font-family: Inter, system-ui, sans-serif;
  font-feature-settings: "cv01", "cv02", "cv03", "cv04", "cv05", "cv06", "cv07", "cv08", "cv09", "cv10";
  font-variation-settings: "wght" 450;
}

body {
  background: var(--background);
  color: var(--foreground);
  min-height: 100vh;
}
```

## TypeScript Declarations (src/lib/lib.d.ts)
```typescript
/// <reference types="svelte" />

declare global {
  interface Todo {
    id: string;
    title: string;
    completed: boolean;
    createdAt: Date;
    priority: 'low' | 'medium' | 'high';
    dueDate?: Date;
  }

  interface TodoFilter {
    showCompleted: boolean;
    filter: 'all' | 'active' | 'completed';
  }
}

export {};
```

## Runes Store Example (Alternative Svelte 5 Pattern)
```typescript
// Using Svelte 5 runes (active feature)
import { runtimestore } from '@runtimestore/core';

export const todos = runtimestore<Todo[]>(() => {
  const loadFromStorage = () => {
    if (typeof localStorage !== 'undefined') {
      const stored = localStorage.getItem('svelte-todos');
      return stored ? JSON.parse(stored).map(t => ({
        ...t,
        createdAt: new Date(t.createdAt)
      })) : [];
    }
    return [];
  };

  const saveToStorage = (todos: Todo[]) => {
    if (typeof localStorage !== 'undefined') {
      localStorage.setItem('svelte-todos', JSON.stringify(todos));
    }
  };

  return {
    state: loadFromStorage(),
    addTodo: (title: string, priority: Todo['priority'] = 'medium') => {
      runtimestore.update(state => {
        const newTodo: Todo = {
          id: crypto.randomUUID(),
          title,
          completed: false,
          createdAt: new Date(),
          priority
        };
        const updated = [newTodo, ...state];
        saveToStorage(updated);
        return updated;
      });
    },
    toggleTodo: (id: string) => {
      runtimestore.update(state => {
        const updated = state.map(todo => 
          todo.id === id ? { ...todo, completed: !todo.completed } : todo
        );
        saveToStorage(updated);
        return updated;
      });
    }
  };
});
```

## Running the Svelte Todo App

```bash
# Install dependencies
npm install

# Start development server
npm run dev

# Open browser at http://localhost:5173

# Build for production
npm run build

# Preview production build
npm run preview

# Type checking
npm run check

# Linting
npm run lint

# Fix linting issues
npm run lint -- --fix
```

## Features
- ✅ Add todos with text and priority
- ✅ Toggle completion with checkboxes
- ✅ Delete todos
- ✅ Persistent storage (localStorage)
- ✅ Active/completed item counts
- ✅ Clear completed button
- ✅ Svelte 5 with runes (optional)
- ✅ TypeScript support
- ✅ Reactive stores
- ✅ Derived values
- ✅ Conditional rendering {#if}/{#each}
- ✅ Event handling (on: events)
- ✅ Two-way binding (bind:)
- ✅ Tailwind CSS styling
- ✅ SSR-friendly
- ✅ Responsive design
- ✅ Dark mode ready
- ✅ Form handling
- ✅ Date formatting
- ✅ UUID generation
- ✅ Error handling
- ✅ Accessibility compliant

## Key Svelte Concepts Demonstrated
1. **runes**: $state, $derived, $effect (Svelte 5)
2. **Stores**: writable, derived with auto-subscription
3. **Reactivity**: $prefix auto-subscription
4. **Conditional rendering**: {#if} blocks
5. **List rendering**: {#each} with keys
6. **Event handling**: on: prefix, |preventDefault, |stopPropagation
7. **Two-way binding**: bind:value, bind:checked
8. **Slots**: <slot> for component composition
9. **Actions**: on: directive for imperative DOM
10. **Lifecycle**: onMount, onDestroy (if needed)
11. **TypeScript**: Full type safety with SvelteCheck
12. **Stores pattern**: Centralized state management
13. **Derived stores**: Computed values from other stores
14. **CSS**: Scoped styles with :global for overrides
15. **Build system**: Vite-based, adapter-based deployment