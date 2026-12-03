from flask import Blueprint, jsonify, request, url_for
from marshmallow import ValidationError

from app.extensions import db
from app.v1.models.customers import (
    Customer,
    customers_list_schema,
    customers_schema,
)

bp = Blueprint("customers", __name__, url_prefix="")


@bp.route("/customers", methods=["GET"])
def get_customers():
    limit = request.args.get("limit", 10, type=int)
    skip = request.args.get("skip", 0, type=int)
    orderby = request.args.get("orderby", "created_at")
    top = request.args.get("$top", limit, type=int)
    skip = request.args.get("$skip", skip, type=int)
    filter_query = request.args.get("$filter")

    query = Customer.query

    if filter_query:
        if "contains" in filter_query:
            field_value = filter_query.split("contains")[1].strip().strip("'\"")
            if "last_name" in filter_query:
                query = query.filter(Customer.last_name.ilike(f"%{field_value}%"))
            if "email" in filter_query:
                query = query.filter(Customer.email.ilike(f"%{field_value}%"))

    sort_field = orderby.lstrip("-")
    descending = orderby.startswith("-") or request.args.get("order", "desc") == "desc"

    if hasattr(Customer, sort_field):
        query = query.order_by(
            getattr(Customer, sort_field).desc()
            if descending
            else getattr(Customer, sort_field).asc()
        )

    total = query.count()
    items = query.offset(skip).limit(top).all()

    next_skip = skip + top
    next_link = (
        url_for("v1.customers.get_customers", skip=next_skip, limit=top, **request.args)
        if next_skip < total
        else None
    )

    result = {
        "value": customers_list_schema.dump(items),
        "count": total,
        "@odata.nextLink": next_link,
    }

    return jsonify(result)


@bp.route("/customers", methods=["POST"])
def create_customer():
    try:
        data = request.get_json()

        if "Idempotency-Key" in request.headers:
            pass

        customer = customers_schema.load(data)
        db.session.add(customer)
        db.session.commit()

        location = url_for("v1.customers.get_customer", customer_id=customer.id)
        return jsonify(customers_schema.dump(customer)), 201, {"Location": location}
    except ValidationError as e:
        return jsonify(
            {
                "error": {
                    "code": "BadRequest",
                    "message": "Validation Error",
                    "target": "body",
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


@bp.route("/customers/<int:customer_id>", methods=["GET"])
def get_customer(customer_id):
    customer = Customer.query.get_or_404(customer_id)
    return jsonify(customers_schema.dump(customer))


@bp.route("/customers/<int:customer_id>", methods=["PUT"])
def update_customer(customer_id):
    customer = Customer.query.get_or_404(customer_id)
    try:
        data = request.get_json()
        customers_schema.load(data, instance=customer)
        db.session.commit()

        return jsonify(customers_schema.dump(customer))
    except ValidationError as e:
        return jsonify(
            {
                "error": {
                    "code": "BadRequest",
                    "message": "Validation Error",
                    "target": "body",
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


@bp.route("/customers/<int:customer_id>", methods=["PATCH"])
def patch_customer(customer_id):
    customer = Customer.query.get_or_404(customer_id)
    try:
        data = request.get_json()
        customers_schema.load(data, instance=customer, partial=True)
        db.session.commit()

        return jsonify(customers_schema.dump(customer))
    except ValidationError as e:
        return jsonify(
            {
                "error": {
                    "code": "BadRequest",
                    "message": "Validation Error",
                    "target": "body",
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


@bp.route("/customers/<int:customer_id>", methods=["DELETE"])
def delete_customer(customer_id):
    customer = Customer.query.get_or_404(customer_id)
    try:
        db.session.delete(customer)
        db.session.commit()

        return "", 204
    except Exception as e:
        db.session.rollback()
        return jsonify({"error": {"code": "InternalError", "message": str(e)}}), 500
