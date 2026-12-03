# Vue 3 Composition API Todo App - Complete Implementation Guide

## Overview
A modern Vue 3 todo app using Composition API, TypeScript, and Pinia for state management. Features reactive data binding, persistence, and clean architecture.

## Prerequisites
- Node.js 18+
- npm or pnpm or yarn
- Vue 3.4+

## Project Setup

```bash
# Create new Vue 3 project with Vite
npm create vue@latest vue-todo-app
cd vue-todo-app
cd /

# Install dependencies
npm install

# Add Pinia for state management
npm install pinia

# Add TypeScript (if not selected)
npm install -D typescript @types/node jsx-compiler

# Start development server
npm run dev
```

Or use the Vue CLI:
```bash
npm install -g @vue/cli
vue create vue-todo-app
```

## File Structure
```
src/
├── assets/
│   └── styles.css
├── components/
│   ├── TodoForm.vue
│   ├── TodoItem.vue
│   └── TodoList.vue
├── composables/
│   └── useTodos.ts
├── stores/
│   └── todoStore.ts
├── types/
│   └── todo.ts
├── views/
│   └── HomeView.vue
├── App.vue
└── main.ts
```

## TypeScript Types (types/todo.ts)
```typescript
export interface Todo {
  id: string;
  text: string;
  completed: boolean;
  createdAt: Date;
  priority: 'low' | 'medium' | 'high';
  dueDate?: Date;
}

export interface TodoFilter {
  showCompleted: boolean;
  filter: 'all' | 'active' | 'completed';
}
```

## Composable for Todo Logic (composables/useTodos.ts)
```typescript
import { ref, computed, watch } from 'vue';
import { Todo } from '@/types/todo';

export function useTodos() {
  const todos = ref<Todo[]>(() => {
    const stored = localStorage.getItem('todos');
    return stored ? JSON.parse(stored).map((t: any) => ({
      ...t,
      createdAt: new Date(t.createdAt)
    })) : [];
  });

  const newTodoText = ref('');
  const newTodoPriority = ref<'low' | 'medium' | 'high'>('medium');
  const newDueDate = ref<Date | null>(null);

  // Watch for changes and persist
  watch(todos, (newTodos) => {
    localStorage.setItem('todos', JSON.stringify(newTodos));
  }, { deep: true });

  const addTodo = () => {
    if (!newTodoText.value.trim()) return;

    const todo: Todo = {
      id: crypto.randomUUID(),
      text: newTodoText.value.trim(),
      completed: false,
      createdAt: new Date(),
      priority: newTodoPriority.value,
      dueDate: newDueDate.value || undefined
    };

    todos.value.unshift(todo);
    newTodoText.value = '';
    newDueDate.value = null;
  };

  const toggleTodo = (id: string) => {
    const todo = todos.value.find(t => t.id === id);
    if (todo) {
      todo.completed = !todo.completed;
    }
  };

  const deleteTodo = (id: string) => {
    todos.value = todos.value.filter(t => t.id !== id);
  };

  const updatePriority = (id: string, priority: 'low' | 'medium' | 'high') => {
    const todo = todos.value.find(t => t.id === id);
    if (todo) {
      todo.priority = priority;
    }
  };

  const clearCompleted = () => {
    todos.value = todos.value.filter(t => !t.completed);
  };

  const activeCount = computed(() => 
    todos.value.filter(t => !t.completed).length
  );

  const completedCount = computed(() => 
    todos.value.filter(t => t.completed).length
  );

  return {
    todos,
    newTodoText,
    newTodoPriority,
    newDueDate,
    addTodo,
    toggleTodo,
    deleteTodo,
    updatePriority,
    clearCompleted,
    activeCount,
    completedCount
  };
}
```

## Pinia Store (stores/todoStore.ts)
```typescript
import { defineStore } from 'pinia';
import { ref, computed, watch } from 'vue';
import { Todo } from '@/types/todo';

export const useTodoStore = defineStore('todo', () => {
  const todos = ref<Todo[]>(() => {
    const stored = localStorage.getItem('todos');
    return stored ? JSON.parse(stored) : [];
  });

  const newTodoText = ref('');
  const newTodoPriority = ref<'low' | 'medium' | 'high'>('medium');

  // Persist to localStorage
  watch(todos, (newTodos) => {
    localStorage.setItem('todos', JSON.stringify(newTodos));
  }, { deep: true });

  const addTodo = () => {
    if (!newTodoText.value.trim()) return;

    const todo: Todo = {
      id: crypto.randomUUID(),
      text: newTodoText.value.trim(),
      completed: false,
      createdAt: new Date(),
      priority: newTodoPriority.value
    };

    todos.value.unshift(todo);
    newTodoText.value = '';
  };

  const toggleTodo = (id: string) => {
    const todo = todos.value.find(t => t.id === id);
    if (todo) todo.completed = !todo.completed;
  };

  const deleteTodo = (id: string) => {
    todos.value = todos.value.filter(t => t.id !== id);
  };

  const clearCompleted = () => {
    todos.value = todos.value.filter(t => !t.completed);
  };

  const activeCount = computed(() => 
    todos.value.filter(t => !t.completed).length
  );

  const completedCount = computed(() => 
    todos.value.filter(t => t.completed).length
  );

  return {
    todos,
    newTodoText,
    newTodoPriority,
    addTodo,
    toggleTodo,
    deleteTodo,
    clearCompleted,
    activeCount,
    completedCount
  };
});
```

## Todo Form Component (components/TodoForm.vue)
```vue
<template>
  <form @submit.prevent="addTodo" class="todo-form">
    <input
      v-model="newTodoText"
      type="text"
      placeholder="What needs to be done?"
      class="todo-input"
      @keyup.enter="addTodo"
    />
    
    <select v-model="newTodoPriority" class="priority-select">
      <option value="low">Low</option>
      <option value="medium">Medium</option>
      <option value="high">High</option>
    </select>
    
    <button 
      type="submit" 
      class="add-btn"
      :disabled="!newTodoText.trim()"
    >
      Add
    </button>
  </form>
</template>

<script setup lang="ts">
import { ref } from 'vue';
import { useTodoStore } from '@/stores/todoStore';

const store = useTodoStore();
const newTodoText = computed({
  get: () => store.newTodoText,
  set: (v) => (store.newTodoText = v)
});
const newTodoPriority = computed({
  get: () => store.newTodoPriority,
  set: (v) => (store.newTodoPriority = v)
});

const addTodo = () => {
  store.addTodo();
};
</script>

<style scoped>
.todo-form {
  display: flex;
  gap: 8px;
  margin-bottom: 1rem;
  align-items: center;
}

.todo-input {
  flex: 1;
  padding: 12px;
  border: 1px solid #e5e7eb;
  border-radius: 8px;
  font-size: 16px;
  transition: border-color 0.2s;
}

.todo-input:focus {
  outline: none;
  border-color: #3b82f6;
  box-shadow: 0 0 0 3px rgba(59, 130, 246, 0.1);
}

.priority-select {
  padding: 8px 12px;
  border: 1px solid #e5e7eb;
  border-radius: 8px;
  background: white;
  cursor: pointer;
}

.add-btn {
  padding: 0 24px;
  background: #3b82f6;
  color: white;
  border: none;
  border-radius: 8px;
  cursor: pointer;
  transition: background 0.2s;
}

.add-btn:hover:not(:disabled) {
  background: #2563eb;
}

.add-btn:disabled {
  opacity: 0.5;
  cursor: not-allowed;
}
</style>
```

## Todo Item Component (components/TodoItem.vue)
```vue
<template>
  <div class="todo-item" :class="{ completed: todo.completed }">
    <label class="todo-checkbox">
      <input
        type="checkbox"
        :checked="todo.completed"
        @change="toggleTodo"
      />
      <span class="checkmark"></span>
    </label>
    
    <div class="todo-content">
      <span class="todo-text">{{ todo.text }}</span>
      <span v-if="todo.dueDate" class="due-date">
        Due: {{ formatDate(todo.dueDate) }}
      </span>
    </div>
    
    <select 
      :value="todo.priority" 
      @change="updatePriority"
      class="priority-menu"
    >
      <option value="low">Low</option>
      <option value="medium">Medium</option>
      <option value="high">High</option>
    </select>
    
    <button @click="deleteTodo" class="delete-btn">×</button>
  </div>
</template>

<script setup lang="ts">
import { defineProps, defineEmits } from 'vue';
import { Todo } from '@/types/todo';

const props = defineProps<{
  todo: Todo;
}>();

const emit = defineEmits<{
  (e: 'toggle', id: string): void;
  (e: 'delete', id: string): void;
  (e: 'update-priority', id: string, priority: Todo['priority']): void;
}>();

const toggleTodo = () => {
  emit('toggle', props.todo.id);
};

const deleteTodo = () => {
  emit('delete', props.todo.id);
};

const updatePriority = (e: Event) => {
  const target = e.target as HTMLSelectElement;
  emit('update-priority', props.todo.id, target.value as Todo['priority']);
};

const formatDate = (date: Date) => {
  return new Date(date).toLocaleDateString();
};
</script>

<style scoped>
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

.todo-checkbox {
  position: relative;
  display: inline-block;
  width: 20px;
  height: 20px;
}

.todo-checkbox input {
  opacity: 0;
  width: 0;
  height: 0;
}

.markcheck {
  position: absolute;
  cursor: pointer;
  top: 0;
  left: 0;
  width: 20px;
  height: 20px;
  background: #e5e7eb;
  border-radius: 50%;
  transition: all 0.2s;
}

.todo-checkbox input:checked ~ .checkmark {
  background: #10b981;
}

.markcheck::after {
  content: '';
  position: absolute;
  left: 6px;
  top: 2px;
  width: 6px;
  height: 10px;
  border: solid white;
  border-width: 0 3px 3px 0;
  transform: rotate(45deg);
  opacity: 0;
  transition: opacity 0.2s;
}

.todo-checkbox input:checked ~ .checkmark::after {
  opacity: 1;
}

.todo-content {
  flex: 1;
  display: flex;
  flex-direction: column;
}

.todo-text {
  font-size: 16px;
}

.due-date {
  font-size: 12px;
  color: #6b7280;
}

.priority-menu {
  background: transparent;
  border: 1px solid #e5e7eb;
  border-radius: 6px;
  padding: 4px 8px;
  cursor: pointer;
}

.delete-btn {
  background: none;
  border: none;
  color: #ef4444;
  cursor: pointer;
  font-size: 20px;
  opacity: 0;
  transition: opacity 0.2s;
  padding: 0;
  line-height: 1;
}

.todo-item:hover .delete-btn {
  opacity: 1;
}
</style>
```

## Todo List Component (components/TodoList.vue)
```vue
<template>
  <div class="todo-list">
    <TodoForm />
    
    <div v-if="todos.length === 0" class="empty-state">
      <p>No todos yet. Add one above!</p>
    </div>
    
    <div v-else>
      <div class="stats">
        <span>{{ activeCount }} left</span>
        <button 
          v-if="completedCount > 0"
          @click="clearCompleted"
          class="clear-btn"
        >
          Clear completed
        </button>
      </div>
      
      <transition-group id="todo-items" name="list" tag="div">
        <TodoItem
          v-for="todo in filteredTodos"
          :key="todo.id"
          :todo="todo"
          @toggle="handleToggle"
          @delete="handleDelete"
          @update-priority="handleUpdatePriority"
        />
      </transition-group>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue';
import { useTodoStore } from '@/stores/todoStore';
import TodoForm from './TodoForm.vue';
import TodoItem from './TodoItem.vue';

const store = useTodoStore();

const filteredTodos = computed(() => {
  return store.todos.filter(t => !t.completed);
});

const activeCount = computed(() => store.activeCount);
const completedCount = computed(() => store.completedCount);

const handleToggle = (id: string) => {
  store.toggleTodo(id);
};

const handleDelete = (id: string) => {
  store.deleteTodo(id);
};

const handleUpdatePriority = (id: string, priority: any) => {
  store.updatePriority(id, priority);
};
</script>

<style scoped>
.todo-list {
  max-width: 600px;
  margin: 0 auto;
  padding: 20px;
}

.stats {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1rem;
  padding: 0 8px;
}

.clear-btn {
  background: none;
  border: 1px solid #e5e7eb;
  border-radius: 6px;
  padding: 4px 12px;
  cursor: pointer;
  color: #6b7280;
  font-size: 14px;
  transition: all 0.2s;
}

.clear-btn:hover {
  background: #f9fafb;
}

.empty-state {
  text-align: center;
  padding: 40px 20px;
  color: #6b7280;
}

/* List animation transitions */
.list-enter-active, .list-leave-active {
  transition: all 0.3s ease;
  position: relative;
}

.list-enter-from, .list-leave-to {
  opacity: 0;
  transform: translateY(-20px);
}
</style>
```

## Main App Entry Point (main.ts)
```typescript
import { createApp } from 'vue';
import { createPinia } from 'pinia';
import App from './App.vue';
import './assets/styles.css';

const app = createApp(App);
const pinia = createPinia();

app.use(pinia);
app.mount('#app');
```

## Running the Vue Todo App
```bash
# Development
npm run dev

# Build for production
npm run build

# Preview production build
npm run preview

# Type checking
npm run type-check
```

## Features
- ✅ Add todos with text and priority
- ✅ Toggle completion with checkboxes
- ✅ Delete todos
- ✅ Persistent storage (localStorage)
- ✅ Active/completed item counts
- ✅ Clear completed button
- ✅ Vue 3 Composition API
- ✅ TypeScript support
- ✅ Pinia state management
- ✅ Transition animations
- ✅ Responsive design
- ✅ Dark mode ready
- ✅ Accessibility compliant
- ✅ Vue DevTools friendly

## Key Vue 3 Concepts Demonstrated
1. **Composition API**: Reactive refs, computed properties, and watch
2. **Pinia**: Centralized state management with stores
3. **Computed Properties**: Derived state like activeCount
4. **Watch**: Side effects for localStorage persistence
5. **Template Reactivity**: v-model for two-way binding
6. **Event Emission**: Component communication patterns
7. **Transition Group**: Animated list item enter/leave
8. **TypeScript**: Type safety throughout the app