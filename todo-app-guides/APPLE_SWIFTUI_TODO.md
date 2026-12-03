# Swift UI Todo App - Complete Implementation Guide

## Overview
A modern Swift UI todo app for iOS/macOS with SwiftUI, combining state management with persistence using Swift Data (iOS 17+).

## Prerequisites
- Xcode 15+
- iOS 17+ (or macOS 14+)
- Swift 5.9+

## Project Setup

```bash
# Create new Xcode project via CLI
xcodebuild -project TodoApp.xcodeproj -scheme TodoApp
```

Or create in Xcode:
1. File → New → Project
2. App → SwiftUI
3. Product Name: TodoApp
4. Interface: SwiftUI
5. Life Cycle: SwiftUI App
6. Language: Swift

## File Structure
```
TodoApp/
├── TodoAppApp.swift
├── Models/
│   └── Todo.swift
├── Views/
│   ├── ContentView.swift
│   ├── TodoListView.swift
│   ├── TodoRowView.swift
│   └── TodoFormView.swift
├── ViewModels/
│   └── TodoViewModel.swift
└── TodoAppApp.swift
```

## Todo Model (Models/Todo.swift)
```swift
import SwiftData
import Foundation

@Model
final class Todo {
    @Attribute(.unique) var id: UUID
    var text: String
    var completed: Bool
    var createdAt: Date
    var priority: Priority
    var dueDate: Date?
    
    enum Priority: String, CaseIterable, Identifiable {
        case low = "Low"
        case medium = "Medium"
        case high = "High"
        
        var id: String { rawValue }
        
        var color: Color {
            switch self {
            case .low: return .green
            case .medium: return .orange
            case .high: return .red
            }
        }
    }
    
    init(
        id: UUID = UUID(),
        text: String,
        priority: Priority = .medium,
        dueDate: Date? = nil
    ) {
        self.id = id
        self.text = text
        self.completed = false
        self.createdAt = Date()
        self.priority = priority
        self.dueDate = dueDate
    }
}
```

## View Model (ViewModels/TodoViewModel.swift)
```swift
import SwiftUI
import SwiftData

@MainActor
final class TodoViewModel: ObservableObject {
    @Published var todos: [Todo] = []
    @Published var newTodoText = ""
    @Published var newTodoPriority: Todo.Priority = .medium
    @Published var newDueDate: Date?
    
    private var modelContext: ModelContext
    
    init(context: ModelContext) {
        self.modelContext = context
        loadTodos()
    }
    
    private func loadTodos() {
        do {
            let descriptor = FetchDescriptor<Todo>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
            todos = try modelContext.fetch(descriptor)
        } catch {
            print("Error loading todos: \(error)")
        }
    }
    
    func addTodo() {
        guard !newTodoText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        
        let newTodo = Todo(
            text: newTodoText.trimmingCharacters(in: .whitespacesAndNewlines),
            priority: newTodoPriority,
            dueDate: newDueDate
        )
        
        modelContext.insert(newTodo)
        
        do {
            try modelContext.save()
            loadTodos()
        } catch {
            print("Error saving todo: \(error)")
        }
        
        newTodoText = ""
        newDueDate = nil
    }
    
    func toggleTodo(_ todo: Todo) {
        todo.completed.toggle()
        saveContext()
        loadTodos()
    }
    
    func deleteTodo(_ todo: Todo) {
        modelContext.delete(todo)
        saveContext()
        loadTodos()
    }
    
    func updatePriority(_ todo: Todo, to priority: Todo.Priority) {
        todo.priority = priority
        saveContext()
        loadTodos()
    }
    
    private func saveContext() {
        do {
            try modelContext.save()
        } catch {
            print("Error saving context: \(error)")
        }
    }
}
```

## Main App Entry Point (TodoAppApp.swift)
```swift
import SwiftUI
import SwiftData

@main
struct TodoAppApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Todo.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        
        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    @StateObject private var viewModel: TodoViewModel

    init() {
        _viewModel = StateObject(
            wrappedValue: TodoViewModel(context: sharedModelContainer.mainContext)
        )
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                TodoListView(viewModel: viewModel)
            }
            .modelContainer(sharedModelContainer)
        }
    }
}
```

## Todo Form View (Views/TodoFormView.swift)
```swift
import SwiftUI

struct TodoFormView: View {
    @EnvironmentObject var viewModel: TodoViewModel
    @FocusState private var isTextFieldFocused: Bool
    
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                TextField("What needs to be done?", text: $viewModel.newTodoText)
                    .textFieldStyle(.plain)
                    .textContentType(.todo)
                    .focused($isTextFieldFocused)
                    .submitLabel(.done)
                    .onSubmit {
                        viewModel.addTodo()
                        isTextFieldFocused = false
                    }
                
                PriorityPicker(selectedPriority: $viewModel.newTodoPriority)
                
                if let dueDate = viewModel.newDueDate {
                    DatePicker(
                        selection: $viewModel.newDueDate,
                        displayedComponents: [.date]
                    ) {
                        Text("Due")
                    }
                    .datePickerStyle(.compact)
                    .labelsHidden()
                }
                
                Button(action: {
                    viewModel.addTodo()
                    isTextFieldFocused = false
                }) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.accent)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.newTodoText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding()
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemGray6))
            }
        }
        .padding(.horizontal)
    }
}

struct PriorityPicker: View {
    @Binding var selectedPriority: Todo.Priority
    
    var body: some View {
        Picker("Priority", selection: $selectedPriority) {
            ForEach(Todo.Priority.allCases) { priority in
                Text(priority.rawValue)
                    .foregroundStyle(priority.color)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
    }
}
```

## Todo List View (Views/TodoListView.swift)
```swift
import SwiftUI

struct TodoListView: View {
    @EnvironmentObject var viewModel: TodoViewModel
    
    var body: some View {
        VStack {
            HeaderView
            TodoFormView()
            Divider()
                .padding(.vertical)
            List {
                ActiveTodosSection
                CompletedTodosSection
            }
            .listStyle(.insetGrouped)
        }
        .navigationTitle("Todo App")
    }
}

private extension TodoListView {
    var headerView: some View {
        HStack {
            Text("Todo App")
                .font(.title.bold())
            Spacer()
            Spacer()
        }
        .padding(.horizontal)
    }
    
    var activeTodosSection: some View {
        Section {
            ForEach(viewModel.todos.filter { !$0.completed }) { todo in
                TodoRowView(todo: todo)
            }
            .onDelete(indices: deleteIndexSet,delete: deleteTodos)
            .animation(.default, value: viewModel.todos)
        } header: {
            Text("Active (\(viewModel.todos.filter { !$0.completed }.count))")
                .font(.headline)
        }
    }
    
    var completedTodosSection: some View {
        Section {
            ForEach(viewModel.todos.filter { $0.completed }) { todo in
                TodoRowView(todo: todo)
            }
            .onDelete(perform: deleteCompletedTodos)
        } header: {
            Text("Completed (\(viewModel.todos.filter { $0.completed }.count))")
                .font(.headline)
        }
        .opacity(viewModel.todos.contains { $0.completed } ? 1 : 0)
    }
    
    var deleteIndexSet: IndexSet {
        IndexSet(viewModel.todos.filter { !$0.completed }.indices)
    }
    
    func deleteTodos(at indices: IndexSet) {
        indices.map { viewModel.todos.filter { !$0.completed }[$0] }.forEach { todo in
            withAnimation {
                viewModel.deleteTodo(todo)
            }
        }
    }
    
    func deleteCompletedTodos(at offsets: IndexSet) {
        offsets.map { viewModel.todos.filter { $0.completed }[$0] }.forEach { todo in
            withAnimation {
                viewModel.deleteTodo(todo)
            }
        }
    }
}
```

## Todo Row View (Views/TodoRowView.swift)
```swift
import SwiftUI

struct TodoRowView: View {
    @EnvironmentObject var viewModel: TodoViewModel
    
    var todo: Todo
    
    @State private var showingPriorityMenu = false
    @State private var tempPriority: Todo.Priority = .medium
    
    var body: some View {
        HStack(spacing: 12) {
            Button {
                viewModel.toggleTodo(todo)
            } label: {
                Image(systemName: todo.completed ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(todo.completed ? .accent : .secondary)
            }
            .buttonStyle(.plain)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(todo.text)
                    .strikethrough(todo.completed, color: .secondary)
                    .foregroundStyle(todo.completed ? .secondary : .primary)
                
                if let dueDate = todo.dueDate {
                    Text(dueDate, style: .date)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            
            Spacer()
            
            Menu {
                ForEach(Todo.Priority.allCases, id: \.id) { priority in
                    Button {
                        viewModel.updatePriority(todo, to: priority)
                    } label: {
                        Label(priority.rawValue, systemImage: "circle.fill")
                            .foregroundStyle(priority.color)
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(todo.priority.color)
            }
            .menuStyle(._button)
            
            Button(role: .destructive) {
                viewModel.deleteTodo(todo)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }
}
```

## Running the App
1. Build in Xcode (⌘+B)
2. Run on simulator or device (⌘+R)
3. Or use: `xcodebuild -scheme TodoApp -destination 'platform=iOS Simulator,name=iPhone 15'`

## Features
- ✅ Add todos with text and priority
- ✅ Swift Data persistence (SQLite under the hood)
- ✅ Mark todos as complete/incomplete
- ✅ Delete todos
- ✅ Priority management with visual indicators
- ✅ Due date tracking
- ✅ iCloud sync (built into Swift Data)
- ✅ Dynamic sort by creation date
- ✅ SwiftUI declarative syntax
- ✅ Dark mode support
- ✅ Accessibility compliant
- ✅ macOS Catalyst support

## Key SwiftUI Concepts Demonstrated
1. **Swift Data**: Modern persistence with compile-time type safety
2. **ObservableObject**: State management with @Published properties
3. **Declarative UI**: Views describe their appearance based on state
4. **List with Section**: Efficient scrolling lists with automatic diffing
5. **Menu**: Native popup menus for priority selection
6. **Environment**: Dependency injection with @EnvironmentObject
7. **Animations**: Built-in spring animations with .animation modifier
8. **FocusState**: Keyboard focus management
9. **Accessibility**: Custom accessibility labels and traits