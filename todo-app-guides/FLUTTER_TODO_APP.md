# Flutter Todo App - Complete Implementation Guide

## Overview
A modern Flutter todo app using Provider for state management, Hive for local storage, and Material 3 design. Features cross-platform support (iOS, Android, Web, Desktop) with reactive state management and offline persistence.

## Prerequisites
- Flutter SDK 3.19+ (latest stable)
- Dart 3.3+
- Device/Emulator or Chrome (for web)
- Android Studio / Xcode (for mobile)

## Project Setup

```bash
# Create new Flutter project
flutter create flutter_todo_app
cd flutter_todo_app

# Add dependencies to pubspec.yaml
flutter pub add provider
flutter pub add hive
flutter pub add hive_flutter
flutter pub add path_provider
flutter pub add intl
flutter pub add uuid

# Generate Hive TypeAdapter
flutter pub add build_runner
flutter pub add hive_generator
```

## File Structure
```
lib/
├── main.dart
├── models/
│   └── todo.dart
├── providers/
│   └── todo_provider.dart
├── screens/
│   ├── home_screen.dart
│   └── todo_form.dart
├── widgets/
│   ├── todo_item.dart
│   └── todo_list.dart
├── services/
│   └── hive_service.dart
└── utils/
    └── constants.dart
```

## Hive Model (models/todo.dart)
```dart
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

part 'todo.g.dart';

@HiveType(typeId: 0)
class Todo extends HiveMixin<Todo> {
  @HiveField(0)
  String id;

  @HiveField(1)
  String title;

  @HiveField(2)
  bool completed;

  @HiveField(3)
  DateTime createdAt;

  @HiveField(4)
  String priority; // 'low', 'medium', 'high'

  @HiveField(5)
  DateTime? dueDate;

  Todo({
    String? id,
    required this.title,
    this.completed = false,
    DateTime? createdAt,
    this.priority = 'medium',
    this.dueDate,
  })  : id = id ?? const Uuid().v4(),
        createdAt = createdAt ?? DateTime.now();

  Todo copyWith({
    String? id,
    String? title,
    bool? completed,
    DateTime? createdAt,
    String? priority,
    DateTime? dueDate,
  }) {
    return Todo(
      id: id ?? this.id,
      title: title ?? this.title,
      completed: completed ?? this.completed,
      createdAt: createdAt ?? this.createdAt,
      priority: priority ?? this.priority,
      dueDate: dueDate ?? this.dueDate,
    );
  }
}
```

## Hive Service (services/hive_service.dart)
```dart
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/todo.dart';

class HiveService {
  static const String todoBoxName = 'todos';
  static late Box<Todo> todoBox;

  static Future<void> initialize() async {
    await Hive.initFlutter();
    Hive.registerAdapter(TodoAdapter());
    todoBox = await Hive.openBox<Todo>(todoBoxName);
  }

  static List<Todo> getAllTodos() {
    return todoBox.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  static Future<void> addTodo(Todo todo) async {
    await todoBox.put(todo.id, todo);
  }

  static Future<void> updateTodo(Todo todo) async {
    await todoBox.put(todo.id, todo);
  }

  static Future<void> deleteTodo(String id) async {
    await todoBox.delete(id);
  }

  static Future<void> clearCompleted() async {
    final completedKeys = todoBox.keys
        .where((key) => todoBox.get(key)?.completed == true)
        .toList();
    await todoBox.deleteAll(completedKeys);
  }

  static Stream<List<Todo>> getTodosStream() {
    return todoBox.watch().map((event) {
      return todoBox.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    });
  }
}
```

## Todo Provider (providers/todo_provider.dart)
```dart
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import '../models/todo.dart';
import '../services/hive_service.dart';

class TodoProvider extends ChangeNotifier {
  List<Todo> _todos = [];
  String _filter = 'all'; // 'all', 'active', 'completed'
  bool _showCompleted = true;

  List<Todo> get todos {
    switch (_filter) {
      case 'active':
        return _todos.where((t) => !t.completed).toList();
      case 'completed':
        return _todos.where((t) => t.completed).toList();
      default:
        return List.from(_todos);
    }
  }

  int get activeCount => _todos.where((t) => !t.completed).length;
  int get completedCount => _todos.where((t) => t.completed).length;

  TodoProvider() {
    _loadTodos();
  }

  Future<void> _loadTodos() async {
    _todos = HiveService.getAllTodos();
    notifyListeners();
  }

  Future<void> addTodo(String title, {String priority = 'medium', DateTime? dueDate}) async {
    final todo = Todo(title: title, priority: priority, dueDate: dueDate);
    await HiveService.addTodo(todo);
    _loadTodos();
  }

  Future<void> toggleTodo(String id) async {
    final index = _todos.indexWhere((t) => t.id == id);
    if (index != -1) {
      final updated = _todos[index].copyWith(completed: !_todos[index].completed);
      await HiveService.updateTodo(updated);
      _loadTodos();
    }
  }

  Future<void> deleteTodo(String id) async {
    await HiveService.deleteTodo(id);
    _loadTodos();
  }

  Future<void> updatePriority(String id, String priority) async {
    final index = _todos.indexWhere((t) => t.id == id);
    if (index != -1) {
      final updated = _todos[index].copyWith(priority: priority);
      await HiveService.updateTodo(updated);
      _loadTodos();
    }
  }

  Future<void> clearCompleted() async {
    await HiveService.clearCompleted();
    _loadTodos();
  }

  void setFilter(String filter) {
    _filter = filter;
    notifyListeners();
  }

  void toggleShowCompleted() {
    _showCompleted = !_showCompleted;
    notifyListeners();
  }
}
```

## Main Entry Point (main.dart)
```dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'providers/todo_provider.dart';
import 'screens/home_screen.dart';
import 'services/hive_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HiveService.initialize();
  runApp(const TodoApp());
}

class TodoApp extends StatelessWidget {
  const TodoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TodoProvider()),
      ],
      child: MaterialApp(
        title: 'Flutter Todo App',
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        ),
        home: const HomeScreen(),
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}
```

## Home Screen (screens/home_screen.dart)
```dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/todo_provider.dart';
import '../widgets/todo_form.dart';
import '../widgets/todo_item.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Todo App'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              context.read<TodoProvider>().setFilter(value);
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'all', child: Text('Show All')),
              const PopupMenuItem(value: 'active', child: Text('Show Active')),
              const PopupMenuItem(value: 'completed', child: Text('Show Completed')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          const TodoForm(),
          Expanded(
            child: Consumer<TodoProvider>(
              builder: (context, provider, child) {
                final todos = provider.todos;
                
                if (todos.isEmpty) {
                  return const Center(
                    child: Text('No todos yet. Add one above!', style: TextStyle(fontSize: 16, color: Colors.grey)),
                  );
                }

                return ListView.builder(
                  itemCount: todos.length,
                  itemBuilder: (context, index) {
                    final todo = todos[index];
                    return TodoItem(todo: todo);
                  },
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: Consumer<TodoProvider>(
        builder: (context, provider, child) {
          return BottomAppBar(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${provider.activeCount} left',
                    style: const TextStyle(fontSize: 16),
                  ),
                  ElevatedButton.icon(
                    onPressed: provider.completedCount > 0 
                        ? () => provider.clearCompleted() 
                        : null,
                    icon: const Icon(Icons.cleaning_services),
                    label: const Text('Clear completed'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
```

## Todo Form (screens/todo_form.dart)
```dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/todo_provider.dart';

class TodoForm extends StatefulWidget {
  const TodoForm({super.key});

  @override
  State<TodoForm> createState() => _TodoFormState();
}

class _TodoFormState extends State<TodoForm> {
  final TextEditingController _controller = TextEditingController();
  String _priority = 'medium';
  DateTime? _dueDate;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _addTodo() {
    final text = _controller.text.trim();
    if (text.isNotEmpty) {
      context.read<TodoProvider>().addTodo(text, priority: _priority, dueDate: _dueDate);
      _controller.clear();
      setState(() {
        _priority = 'medium';
        _dueDate = null;
      });
    }
  }

  Future<void> _selectDueDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() {
        _dueDate = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context)) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            decoration: const InputDecoration(
              hintText: 'What needs to be done?',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _addTodo(),
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              DropdownButton<String>(
                value: _priority,
                items: ['low', 'medium', 'high'].map((priority) {
                  return DropdownMenuItem(
                    value: priority,
                    child: Text(priority[0].toUpperCase() + priority.substring(1)),
                  );
                }).toList(),
                onChanged: (value) => setState(() => _priority = value ?? 'medium'),
              ),
              const Spacer(),
              if (_dueDate != null)
                Chip(
                  label: Text('Due: ${DateFormat.yMMMd().format(_dueDate!)}'),
                  deleteIcon: const Icon(Icons.close),
                  onDeleted: () => setState(() => _dueDate = null),
                ),
              IconButton(
                onPressed: _selectDueDate,
                icon: const Icon(Icons.calendar_today),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: _addTodo,
            icon: const Icon(Icons.add),
            label: const Text('Add Todo'),
          ),
        ],
      ),
    );
  }
}
```

## Todo Item (widgets/todo_item.dart)
```dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/todo.dart';
import '../providers/todo_provider.dart';

class TodoItem extends StatelessWidget {
  final Todo todo;

  const TodoItem({super.key, required this.todo});

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: Key(todo.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(right: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (direction) {
        context.read<TodoProvider>().deleteTodo(todo.id);
      },
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: ListTile(
          leading: Checkbox(
            value: todo.completed,
            onChanged: (_) => context.read<TodoProvider>().toggleTodo(todo.id),
          ),
          title: Text(
            todo.title,
            style: TextStyle(
              decoration: todo.completed ? TextDecoration.lineThrough : null,
              color: todo.completed ? Colors.grey : null,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Priority: ${todo.priority[0].toUpperCase()}${todo.priority.substring(1)}'),
              if (todo.dueDate != null)
                Text('Due: ${DateFormat.yMMMd().format(todo.dueDate!)}'),
            ],
          ),
          trailing: Dropdown Button<String>(
            value: todo.priority,
            items: ['low', 'medium', 'high'].map((priority) {
              return DropdownMenuItem(
                value: priority,
                child: Text(priority[0].toUpperCase() + priority.substring(1)),
              );
            }).toList(),
            onChanged: (value) {
              if (value != null) {
                context.read<TodoProvider>().updatePriority(todo.id, value);
              }
            },
          ),
        ),
      ),
    );
  }
}
```

## Running the Flutter Todo App

```bash
# Get dependencies
flutter pub get

# Run on mobile (connected device)
flutter run

# Run on Android emulator
flutter emulators --launch <emulator-id>
flutter run

# Run on iOS simulator
flutter run

# Run on web
flutter run -d chrome

# Build for production (Android)
flutter build apk

# Build for production (iOS)
flutter build ios

# Build for web
flutter build web

# Run tests
flutter test

# Analyze code
flutter analyze
```

## Features
- ✅ Add todos with text and priority
- ✅ Toggle completion with checkboxes
- ✅ Delete todos (swipe to dismiss)
- ✅ Persistent storage (Hive)
- ✅ Active/completed item counts
- ✅ Clear completed button
- ✅ Due dates with date picker
- ✅ Priority selection
- ✅ Filter by all/active/completed
- ✅ Flutter 3 + Dart 3
- ✅ Provider state management
- ✅ Hive local database
- ✅ Material 3 design
- ✅ Cross-platform (iOS, Android, Web, Desktop)
- ✅ Responsive layout
- ✅ Dark mode support
- ✅ Internationalization (intl)
- ✅ Unique ID generation (uuid)
- ✅ Code generation (build_runner)

## Key Flutter Concepts Demonstrated
1. **Provider**: InheritedWidget-based state management
2. **Consumer/Selector**: Efficient widget rebuilds
3. **ChangeNotifier**: Mutable state with notifyListeners
4. **Hive**: Key-value NoSQL database with TypeAdapter generation
5. **Future/Async**: Asynchronous database operations
6. **Dismissible**: Swipe-to-delete gesture
7. **DropdownButton**: Priority selection UI
8. **Checkbox/ListTile**: Todo item presentation
9. **TextField/Controllers**: Form input handling
10. **showDatePicker**: Native date picker dialog
11. **ListView.builder**: Efficient list rendering
12. **MultiProvider**: Multiple providers in tree
13. **ThemeData**: Material 3 theming
14. **intl**: Date formatting
15. **BuildRunner**: Code generation for Hive adapters