from flask import Blueprint, jsonify, url_for

bp = Blueprint("health", __name__, url_prefix="")


@bp.route("/health", methods=["GET"])
def health_check():
    return jsonify(
        {
            "status": "healthy",
            "message": "API is running",
            "_links": {"self": url_for("v1.health.health_check")},
        }
    )
