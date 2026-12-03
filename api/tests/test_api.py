import pytest
from app import create_app


@pytest.fixture
def app():
    app = create_app()
    app.config["TESTING"] = True
    app.config["SQLALCHEMY_DATABASE_URI"] = "sqlite:///:memory:"
    with app.app_context():
        from app.extensions import db

        db.create_all()
    yield app


@pytest.fixture
def client(app):
    return app.test_client()


def test_health_check(client):
    response = client.get("/health")
    assert response.status_code == 200
    data = response.get_json()
    assert data["status"] == "healthy"


def test_get_products_empty(client):
    response = client.get("/v1/products")
    assert response.status_code == 200
    data = response.get_json()
    assert "value" in data
    assert "count" in data


def test_create_product(client):
    product_data = {
        "name": "Test Product",
        "description": "A test product",
        "price": 29.99,
        "sku": "TEST001",
    }
    response = client.post("/v1/products", json=product_data)
    assert response.status_code == 201
    assert response.get_json()["name"] == "Test Product"
    assert "Location" in response.headers


def test_create_customer(client):
    customer_data = {
        "email": "test@example.com",
        "first_name": "John",
        "last_name": "Doe",
    }
    response = client.post("/v1/customers", json=customer_data)
    assert response.status_code == 201
    assert response.get_json()["email"] == "test@example.com"
    assert "Location" in response.headers


def test_create_order(client):
    customer_data = {
        "email": "customer@example.com",
        "first_name": "Jane",
        "last_name": "Smith",
    }
    customer_response = client.post("/v1/customers", json=customer_data)
    customer_id = customer_response.get_json()["id"]

    product_data = {
        "name": "Product 1",
        "description": "Test product",
        "price": 19.99,
        "sku": "PROD001",
    }
    product_response = client.post("/v1/products", json=product_data)
    product_id = product_response.get_json()["id"]

    order_data = {
        "customer_id": customer_id,
        "items": [{"product_id": product_id, "quantity": 2}],
    }
    response = client.post("/v1/orders", json=order_data)
    assert response.status_code == 201
    assert response.get_json()["customer_id"] == customer_id
    assert "Location" in response.headers


def test_pagination(client):
    for i in range(3):
        client.post(
            "/v1/products",
            json={
                "name": f"Product {i}",
                "description": f"Desc {i}",
                "price": 10.00 + i,
                "sku": f"PROD{i:03d}",
            },
        )

    response = client.get("/v1/products?limit=2")
    assert response.status_code == 200
    data = response.get_json()
    assert len(data["value"]) == 2
    assert data["count"] == 3


def test_delete_product(client):
    response = client.post(
        "/v1/products",
        json={
            "name": "To Delete",
            "description": "Desc",
            "price": 10.00,
            "sku": "DELETE001",
        },
    )
    product_id = response.get_json()["id"]

    delete_response = client.delete(f"/v1/products/{product_id}")
    assert delete_response.status_code == 204


def test_error_handling(client):
    response = client.get("/v1/products/99999")
    assert response.status_code == 404
    data = response.get_json()
    assert "error" in data
    assert data["error"]["code"] == "NotFound"
