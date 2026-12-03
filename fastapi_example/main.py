from typing import Optional
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

app = FastAPI(title="FastAPI Example", version="1.0.0")

class Item(BaseModel):
    name: str
    description: Optional[str] = None
    price: float
    tax: Optional[float] = None

class User(BaseModel):
    id: int
    name: str
    email: str

items_db = {}
users_db = {}

@app.get("/", status_code=200)
async def root():
    return {"message": "Welcome to FastAPI"}

@app.get("/users", status_code=200)
async def list_users():
    return {"users": list(users_db.values())}

@app.get("/users/{user_id}", status_code=200)
async def get_user(user_id: int):
    if user_id not in users_db:
        raise HTTPException(status_code=404, detail="User not found")
    return {"user": users_db[user_id]}

@app.post("/users", status_code=201)
async def create_user(user: User):
    if user.id in users_db:
        raise HTTPException(status_code=400, detail="User already exists")
    users_db[user.id] = user
    return {"message": "User created", "user": user}

@app.put("/users/{user_id}", status_code=200)
async def update_user(user_id: int, user: User):
    if user_id != user.id:
        raise HTTPException(status_code=400, detail="User ID mismatch")
    if user_id not in users_db:
        raise HTTPException(status_code=404, detail="User not found")
    users_db[user_id] = user
    return {"message": "User updated", "user": user}

@app.delete("/users/{user_id}", status_code=200)
async def delete_user(user_id: int):
    if user_id not in users_db:
        raise HTTPException(status_code=404, detail="User not found")
    del users_db[user_id]
    return {"message": "User deleted"}

@app.post("/items", status_code=201)
async def create_item(item: Item):
    item_id = len(items_db) + 1
    items_db[item_id] = item
    return {"message": "Item created", "item": item, "id": item_id}

@app.get("/items/{item_id}", status_code=200)
async def get_item(item_id: int):
    if item_id not in items_db:
        raise HTTPException(status_code=404, detail="Item not found")
    return {"item": items_db[item_id], "id": item_id}

@app.get("/health", status_code=200)
async def health_check():
    return {"status": "healthy"}