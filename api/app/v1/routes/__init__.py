from flask import Blueprint
from .health import bp as health_bp
from .products import bp as products_bp
from .customers import bp as customers_bp
from .orders import bp as orders_bp

# Aggregate all route blueprints under a single parent for easy registration
bp = Blueprint('v1_routes', __name__)
bp.register_blueprint(health_bp)
bp.register_blueprint(products_bp)
bp.register_blueprint(customers_bp)
bp.register_blueprint(orders_bp)
