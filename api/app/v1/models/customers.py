from datetime import datetime
from typing import Any

from app.extensions import db
from flask import url_for
from marshmallow import ValidationError, fields, validates_schema
from marshmallow_sqlalchemy import SQLAlchemyAutoSchema


class Customer(db.Model):
    __tablename__ = "customers"

    id = db.Column(db.Integer, primary_key=True)
    email = db.Column(db.String(256), unique=True, nullable=False)
    first_name = db.Column(db.String(128), nullable=False)
    last_name = db.Column(db.String(128), nullable=False)
    phone = db.Column(db.String(32))
    address = db.Column(db.Text)
    date_of_birth = db.Column(db.Date)
    is_verified = db.Column(db.Boolean, default=False)
    preferred_currency = db.Column(db.String(3), default="USD")
    created_at = db.Column(db.DateTime, default=datetime.utcnow)
    updated_at = db.Column(
        db.DateTime, default=datetime.utcnow, onupdate=datetime.utcnow
    )

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "email": self.email,
            "first_name": self.first_name,
            "last_name": self.last_name,
            "phone": self.phone,
            "address": self.address,
            "date_of_birth": self.date_of_birth.isoformat()
            if self.date_of_birth
            else None,
            "is_verified": self.is_verified,
            "preferred_currency": self.preferred_currency,
            "created_at": self.created_at.isoformat() if self.created_at else None,
            "updated_at": self.updated_at.isoformat() if self.updated_at else None,
            "_links": {
                "self": url_for("v1.customers.get_customer", customer_id=self.id),
                "collection": url_for("v1.customers.get_customers"),
                "orders": url_for(
                    "v1.orders.get_orders_by_customer", customer_id=self.id
                ),
            },
        }


class CustomerSchema(SQLAlchemyAutoSchema):
    class Meta:
        model = Customer
        load_instance = True
        sqla_session = db.session

    date_of_birth = fields.Date(allow_none=True)

    @validates_schema
    def validate_email(self, data, **kwargs):
        if "email" in data and not data["email"].endswith("@"):
            raise ValidationError("Invalid email address")


customers_schema = CustomerSchema()
customers_list_schema = CustomerSchema(many=True)
