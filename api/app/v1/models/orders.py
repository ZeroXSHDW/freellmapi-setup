from datetime import datetime
from enum import Enum
from typing import Any

from app.extensions import db
from app.v1.models.customers import Customer
from app.v1.models.products import Product
from flask import url_for
from marshmallow import ValidationError, fields, validates_schema
from marshmallow_sqlalchemy import SQLAlchemyAutoSchema


class OrderStatus(Enum):
    PENDING = "pending"
    CONFIRMED = "confirmed"
    SHIPPED = "shipped"
    DELIVERED = "delivered"
    CANCELLED = "cancelled"


class Order(db.Model):
    __tablename__ = "orders"

    id = db.Column(db.Integer, primary_key=True)
    order_number = db.Column(db.String(64), unique=True, nullable=False)
    customer_id = db.Column(db.Integer, db.ForeignKey("customers.id"), nullable=False)
    status = db.Column(db.Enum(OrderStatus), default=OrderStatus.PENDING)
    total_amount = db.Column(db.Numeric(10, 2), nullable=False)
    currency = db.Column(db.String(3), default="USD")
    items = db.relationship(
        "OrderItem", backref="order", lazy=True, cascade="all, delete-orphan"
    )
    shipping_address = db.Column(db.Text)
    billing_address = db.Column(db.Text)
    notes = db.Column(db.Text)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)
    updated_at = db.Column(
        db.DateTime, default=datetime.utcnow, onupdate=datetime.utcnow
    )

    customer = db.relationship(Customer, backref="orders")

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "order_number": self.order_number,
            "customer_id": self.customer_id,
            "status": self.status.value,
            "total_amount": float(self.total_amount),
            "currency": self.currency,
            "items": [item.to_dict() for item in self.items],
            "shipping_address": self.shipping_address,
            "billing_address": self.billing_address,
            "notes": self.notes,
            "created_at": self.created_at.isoformat() if self.created_at else None,
            "updated_at": self.updated_at.isoformat() if self.updated_at else None,
            "_links": {
                "self": url_for("v1.orders.get_order", order_id=self.id),
                "collection": url_for("v1.orders.get_orders"),
                "customer": url_for(
                    "v1.customers.get_customer", customer_id=self.customer_id
                ),
            },
        }


class OrderItem(db.Model):
    __tablename__ = "order_items"

    id = db.Column(db.Integer, primary_key=True)
    order_id = db.Column(db.Integer, db.ForeignKey("orders.id"), nullable=False)
    product_id = db.Column(db.Integer, db.ForeignKey("products.id"), nullable=False)
    quantity = db.Column(db.Integer, nullable=False)
    unit_price = db.Column(db.Numeric(10, 2), nullable=False)
    total_price = db.Column(db.Numeric(10, 2), nullable=False)

    product = db.relationship(Product)

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "order_id": self.order_id,
            "product_id": self.product_id,
            "product_name": self.product.name if self.product else None,
            "quantity": self.quantity,
            "unit_price": float(self.unit_price),
            "total_price": float(self.total_price),
        }


class OrderSchema(SQLAlchemyAutoSchema):
    class Meta:
        model = Order
        load_instance = True
        sqla_session = db.session

    status = fields.String()
    items = fields.Nested("OrderSchemaNested", many=True)
    total_amount = fields.Decimal(as_string=True)

    @validates_schema
    def validate_total(self, data, **kwargs):
        if "total_amount" in data and data["total_amount"] < 0:
            raise ValidationError("Total amount cannot be negative")


class OrderSchemaNested(SQLAlchemyAutoSchema):
    class Meta:
        model = Order
        load_instance = True
        sqla_session = db.session

    status = fields.String()
    items = fields.Nested("OrderItemSchema", many=True)
    total_amount = fields.Decimal(as_string=True)


class OrderItemSchema(SQLAlchemyAutoSchema):
    class Meta:
        model = OrderItem
        load_instance = True
        sqla_session = db.session

    unit_price = fields.Decimal(as_string=True)
    total_price = fields.Decimal(as_string=True)


orders_schema = OrderSchema()
orders_list_schema = OrderSchema(many=True)
