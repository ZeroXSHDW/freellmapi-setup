const todos = [];
let nextId = 1;

function addTodo(text) {
    todos.push({ id: nextId++, text, completed: false });
}

function toggleTodo(id) {
    const todo = todos.find(t => t.id === id);
    if (todo) todo.completed = !todo.completed;
}

function deleteTodo(id) {
    const index = todos.findIndex(t => t.id === id);
    if (index !== -1) todos.splice(index, 1);
}

module.exports = { addTodo, toggleTodo, deleteTodo, todos };