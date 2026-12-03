from flask import Flask
from flask_cors import CORS
from app.config import Config
from app.extensions import db, migrate, ma

def create_app(config_class=Config):
    app = Flask(__name__)
    app.config.from_object(config_class)
    
    CORS(app)
    
    db.init_app(app)
    ma.init_app(app)
    migrate.init_app(app, db)
    
    from app.v1.routes import bp as api_bp
    app.register_blueprint(api_bp, url_prefix='/v1')
    
    from app.errors import register_error_handlers
    register_error_handlers(app)
    
    return app