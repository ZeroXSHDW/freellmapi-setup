from flask import Blueprint

bp = Blueprint("api", __name__)

from app.v1 import routes
