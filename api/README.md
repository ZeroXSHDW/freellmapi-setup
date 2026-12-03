# FreeLLM API

A RESTful API implementation following Richardson Maturity Model Level 3 (HATEOAS) and Google API design guidelines.

## Features

- **RESTful Endpoints**: Products, Customers, Orders with full CRUD operations
- **HATEOAS**: Hypermedia links for navigation between resources
- **Pagination**: Standardized pagination with metadata
- **Validation**: Comprehensive input validation using Marshmallow
- **Error Handling**: RFC 7807 compliant error responses
- **Database**: SQLAlchemy ORM with SQLite (development) and PostgreSQL (production)
- **Testing**: Pytest test suite

## API Endpoints

### Health Check
- `GET /v1/health` - API health check

### Products
- `GET /v1/products` - List products (with pagination, sorting, filtering)
- `POST /v1/products` - Create new product
- `GET /v1/products/<id>` - Get specific product
- `PUT /v1/products/<id>` - Update product
- `PATCH /v1/products/<id>` - Partial update product
- `DELETE /v1/products/<id>` - Delete product (soft delete)

### Customers
- `GET /v1/customers` - List customers (with pagination, sorting)
- `POST /v1/customers` - Create new customer
- `GET /v1/customers/<id>` - Get specific customer
- `PUT /v1/customers/<id>` - Update customer
- `PATCH /v1/customers/<id>` - Partial update customer
- `DELETE /v1/customers/<id>` - Deactivate customer
- `GET /v1/orders/customer/<id>` - Get customer's orders

### Orders
- `GET /v1/orders` - List orders (with pagination, filtering by customer/status)
- `POST /v1/orders` - Create new order
- `GET /v1/orders/<id>` - Get specific order
- `PUT /v1/orders/<id>` - Update order
- `PATCH /v1/orders/<id>` - Partial update order
- `DELETE /v1/orders/<id>` - Cancel order

## Query Parameters

### Pagination
- `page` - Page number (default: 1)
- `per_page` - Items per page (default: 10)

### Sorting
- `sort` - Field to sort by (default: created_at)
- `order` - Sort direction: 'asc' or 'desc' (default: desc)

### Filtering
- `customer_id` - Filter orders by customer ID
- `status` - Filter orders by status (pending, confirmed, shipped, delivered, cancelled)

## Example Usage

```bash
# Start the API
python -m api

# Test with curl
curl -X GET http://localhost:5000/v1/health
curl -X GET http://localhost:5000/v1/products
curl -X POST http://localhost:5000/v1/products \
  -H "Content-Type: application/json" \
  -d '{"name":"Product 1","description":"Test","price":19.99,"sku":"TEST001"}'
```

## Testing

```bash
# Install dependencies
pip install -r requirements.txt

# Run tests
pytest
```

## Database Setup

```bash
# Initialize database
flask db init

# Create migration
flask db migrate -m "Initial migration"

# Apply migration
flask db upgrade
```

## Configuration

Environment variables:
- `SECRET_KEY` - Flask secret key
- `DATABASE_URL` - Database connection URL
- `FLASK_ENV` - Environment (development/testing/production)