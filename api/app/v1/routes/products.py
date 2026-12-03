from flask import Blueprint, jsonify, request, url_for
from marshmallow import ValidationError

from app.extensions import db
from app.v1.models.products import (
    Product,
    products_list_schema,
    products_schema,
)

bp = Blueprint("products", __name__, url_prefix="")


def build_pagination_links(endpoint, **kwargs):
    args = request.args.to_dict()
    args.update(kwargs)
    return {
        "self": url_for(endpoint, **args),
        "next": url_for(endpoint, **{**args, "page": kwargs.get("page", 1) + 1})
        if kwargs.get("page", 1) < kwargs.get("pages", 1)
        else None,
    }


@bp.route("/products", methods=["GET"])
def get_products():
    limit = request.args.get("limit", 10, type=int)
    skip = request.args.get("skip", 0, type=int)
    orderby = request.args.get("orderby", "created_at")
    top = request.args.get("$top", limit, type=int)
    skip = request.args.get("$skip", skip, type=int)

    query = Product.query.filter_by(is_active=True)

    sort_field = orderby.lstrip("-")
    descending = orderby.startswith("-") or request.args.get("order", "desc") == "desc"

    if hasattr(Product, sort_field):
        query = query.order_by(
            getattr(Product, sort_field).desc()
            if descending
            else getattr(Product, sort_field).asc()
        )

    total = query.count()
    items = query.offset(skip).limit(top).all()

    next_skip = skip + top
    next_link = (
        url_for("v1.products.get_products", skip=next_skip, limit=top, **request.args)
        if next_skip < total
        else None
    )

    result = {
        "value": products_list_schema.dump(items),
        "count": total,
        "@odata.nextLink": next_link,
    }

    return jsonify(result)


@bp.route("/products", methods=["POST"])
def create_product():
    try:
        data = request.get_json()

        if "Idempotency-Key" in request.headers:
            pass

        product = products_schema.load(data)
        db.session.add(product)
        db.session.commit()

        location = url_for("v1.products.get_product", product_id=product.id)
        return jsonify(products_schema.dump(product)), 201, {"Location": location}
    except ValidationError as e:
        return jsonify(
            {
                "error": {
                    "code": "BadRequest",
                    "message": "Validation Error",
                    "details": [
                        {"target": field, "message": msg}
                        for field, msgs in e.messages.items()
                        for msg in msgs
                    ],
                }
            }
        ), 400
    except Exception as e:
        db.session.rollback()
        return jsonify({"error": {"code": "InternalError", "message": str(e)}}), 500


@bp.route("/products/<int:product_id>", methods=["GET"])
def get_product(product_id):
    product = Product.query.get_or_404(product_id)
    return jsonify(products_schema.dump(product))


@bp.route("/products/<int:product_id>", methods=["PUT"])
def update_product(product_id):
    product = Product.query.get_or_404(product_id)
    try:
        data = request.get_json()
        products_schema.load(data, instance=product)
        db.session.commit()

        return jsonify(products_schema.dump(product))
    except ValidationError as e:
        return jsonify(
            {
                "error": {
                    "code": "BadRequest",
                    "message": "Validation Error",
                    "details": [
                        {"target": field, "message": msg}
                        for field, msgs in e.messages.items()
                        for msg in msgs
                    ],
                }
            }
        ), 400
    except Exception as e:
        db.session.rollback()
        return jsonify({"error": {"code": "InternalError", "message": str(e)}}), 500


@bp.route("/products/<int:product_id>", methods=["PATCH"])
def patch_product(product_id):
    product = Product.query.get_or_404(product_id)
    try:
        data = request.get_json()
        products_schema.load(data, instance=product, partial=True)
        db.session.commit()

        return jsonify(products_schema.dump(product))
    except ValidationError as e:
        return jsonify(
            {
                "error": {
                    "code": "BadRequest",
                    "message": "Validation Error",
                    "details": [
                        {"target": field, "message": msg}
                        for field, msgs in e.messages.items()
                        for msg in msgs
                    ],
                }
            }
        ), 400
    except Exception as e:
        db.session.rollback()
        return jsonify({"error": {"code": "InternalError", "message": str(e)}}), 500


@bp.route("/products/<int:product_id>", methods=["DELETE"])
def delete_product(product_id):
    product = Product.query.get_or_404(product_id)
    try:
        product.is_active = False
        db.session.commit()

        return "", 204
    except Exception as e:
        db.session.rollback()
        return jsonify({"error": {"code": "InternalError", "message": str(e)}}), 500
