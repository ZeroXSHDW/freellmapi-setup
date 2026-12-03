from datetime import datetime
from typing import Any

from app.extensions import db, ma
from flask import url_for
from marshmallow import ValidationError, fields, validates_schema
from marshmallow_sqlalchemy import SQLAlchemyAutoSchema


class Product(db.Model):
    __tablename__ = "products"

    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(256), nullable=False, unique=True)
    description = db.Column(db.Text)
    price = db.Column(db.Numeric(10, 2), nullable=False)
    sku = db.Column(db.String(128), unique=True)
    inventory_count = db.Column(db.Integer, default=0)
    is_active = db.Column(db.Boolean, default=True)
    category = db.Column(db.String(128))
    tags = db.Column(db.Text)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)
    updated_at = db.Column(
        db.DateTime, default=datetime.utcnow, onupdate=datetime.utcnow
    )

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "name": self.name,
            "description": self.description,
            "price": float(self.price),
            "sku": self.sku,
            "inventory_count": self.inventory_count,
            "is_active": self.is_active,
            "category": self.category,
            "tags": self.tags.split(",") if self.tags else [],
            "created_at": self.created_at.isoformat() if self.created_at else None,
            "updated_at": self.updated_at.isoformat() if self.updated_at else None,
            "_links": {
                "self": url_for("v1.products.get_product", product_id=self.id),
                "collection": url_for("v1.products.get_products"),
            },
        }


class ProductSchema(SQLAlchemyAutoSchema):
    class Meta:
        model = Product
        load_instance = True
        sqla_session = db.session

    tags = fields.List(fields.String(), dump_only=True)
    price = fields.Decimal(as_string=True)

    @validates_schema
    def validate_price(self, data, **kwargs):
        if "price" in data and data["price"] < 0:
            raise ValidationError("Price cannot be negative")


class PaginatedProductSchema(ma.Schema):
    items = fields.Method("paginate_items")
    total = fields.Integer()
    page = fields.Integer()
    per_page = fields.Integer()
    total_pages = fields.Integer()
    _links = fields.Dict()

    def paginate_items(self, obj):
        return ProductSchema(many=True).dump(obj["items"])


products_schema = ProductSchema()
products_list_schema = ProductSchema(many=True)
