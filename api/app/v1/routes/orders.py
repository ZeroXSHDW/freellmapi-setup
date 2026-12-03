from datetime import datetime

from flask import Blueprint, jsonify, request, url_for
from marshmallow import ValidationError

from app.extensions import db
from app.v1.models.customers import Customer
from app.v1.models.orders import (
    Order,
    OrderItem,
    orders_list_schema,
    orders_schema,
)
from app.v1.models.products import Product

bp = Blueprint("orders", __name__, url_prefix="")


@bp.route("/orders", methods=["GET"])
def get_orders():
    limit = request.args.get("limit", 10, type=int)
    skip = request.args.get("skip", 0, type=int)
    orderby = request.args.get("orderby", "created_at")
    top = request.args.get("$top", limit, type=int)
    skip = request.args.get("$skip", skip, type=int)
    customer_id = request.args.get("customer_id", type=int)
    status = request.args.get("status")
    filter_query = request.args.get("$filter")

    query = Order.query

    if customer_id:
        query = query.filter_by(customer_id=customer_id)
    if status:
        query = query.filter_by(status=status)
    if filter_query:
        if "total_amount" in filter_query and "gt" in filter_query:
            value = float(filter_query.split("gt")[1].strip().strip("'\" "))
            query = query.filter(Order.total_amount > value)
        if "total_amount" in filter_query and "lt" in filter_query:
            value = float(filter_query.split("lt")[1].strip().strip("'\" "))
            query = query.filter(Order.total_amount < value)

    sort_field = orderby.lstrip("-")
    descending = orderby.startswith("-") or request.args.get("order", "desc") == "desc"

    if hasattr(Order, sort_field):
        query = query.order_by(
            getattr(Order, sort_field).desc()
            if descending
            else getattr(Order, sort_field).asc()
        )

    total = query.count()
    items = query.offset(skip).limit(top).all()

    next_skip = skip + top
    next_link = (
        url_for("v1.orders.get_orders", skip=next_skip, limit=top, **request.args)
        if next_skip < total
        else None
    )

    result = {
        "value": orders_list_schema.dump(items),
        "count": total,
        "@odata.nextLink": next_link,
    }

    return jsonify(result)


@bp.route("/orders", methods=["POST"])
def create_order():
    try:
        data = request.get_json()

        if "Idempotency-Key" in request.headers:
            pass

        customer_id = data.get("customer_id")
        items_data = data.get("items", [])

        customer = Customer.query.get_or_404(customer_id)

        order = Order(
            customer_id=customer_id,
            order_number=f"ORD-{datetime.now().strftime('%Y%m%d%H%M%S')}",
            total_amount=0,
        )

        total_amount = 0
        for item_data in items_data:
            product = Product.query.get_or_404(item_data["product_id"])
            quantity = item_data["quantity"]
            unit_price = product.price

            order_item = OrderItem(
                product_id=product.id,
                quantity=quantity,
                unit_price=unit_price,
                total_price=unit_price * quantity,
            )
            order.items.append(order_item)
            total_amount += unit_price * quantity

        order.total_amount = total_amount
        db.session.add(order)
        db.session.commit()

        location = url_for("v1.orders.get_order", order_id=order.id)
        return jsonify(orders_schema.dump(order)), 201, {"Location": location}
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


@bp.route("/orders/<int:order_id>", methods=["GET"])
def get_order(order_id):
    order = Order.query.get_or_404(order_id)
    return jsonify(orders_schema.dump(order))


@bp.route("/orders/<int:order_id>", methods=["PUT"])
def update_order(order_id):
    order = Order.query.get_or_404(order_id)
    try:
        data = request.get_json()
        orders_schema.load(data, instance=order)
        db.session.commit()

        return jsonify(orders_schema.dump(order))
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


@bp.route("/orders/<int:order_id>", methods=["PATCH"])
def patch_order(order_id):
    order = Order.query.get_or_404(order_id)
    try:
        data = request.get_json()
        orders_schema.load(data, instance=order, partial=True)
        db.session.commit()

        return jsonify(orders_schema.dump(order))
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


@bp.route("/orders/<int:order_id>", methods=["DELETE"])
def delete_order(order_id):
    order = Order.query.get_or_404(order_id)
    try:
        db.session.delete(order)
        db.session.commit()

        return "", 204
    except Exception as e:
        db.session.rollback()
        return jsonify({"error": {"code": "InternalError", "message": str(e)}}), 500


@bp.route("/orders/customer/<int:customer_id>", methods=["GET"])
def get_orders_by_customer(customer_id):
    customer = Customer.query.get_or_404(customer_id)
    limit = request.args.get("limit", 10, type=int)
    skip = request.args.get("skip", 0, type=int)

    query = Order.query.filter_by(customer_id=customer_id)

    total = query.count()
    items = query.offset(skip).limit(limit).all()

    next_skip = skip + limit
    next_link = (
        url_for(
            "v1.orders.get_orders_by_customer",
            customer_id=customer_id,
            skip=next_skip,
            limit=limit,
            **request.args,
        )
        if next_skip < total
        else None
    )

    result = {
        "value": orders_list_schema.dump(items),
        "count": total,
        "@odata.nextLink": next_link,
    }

    return jsonify(result)
