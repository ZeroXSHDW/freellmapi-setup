from flask import jsonify
from marshmallow import ValidationError as MarshmallowValidationError
from sqlalchemy.exc import IntegrityError
from werkzeug.exceptions import BadRequest, UnprocessableEntity, Conflict


class ValidationError(Exception):
    pass


def register_error_handlers(app):
    """
    Phase 2: Centralized error response handler
    Proper HTTP status codes for all error scenarios
    """
    
    @app.errorhandler(400)
    def bad_request(error):
        return jsonify({
            'error': 'Bad Request',
            'message': str(error),
            'status': 400
        }), 400
    
    @app.errorhandler(404)
    def not_found(error):
        return jsonify({
            'error': 'Not Found',
            'message': str(error),
            'status': 404
        }), 404
    
    @app.errorhandler(405)
    def method_not_allowed(error):
        return jsonify({
            'error': 'Method Not Allowed',
            'message': str(error),
            'status': 405
        }), 405
    
    @app.errorhandler(409)
    def conflict(error):
        return jsonify({
            'error': 'Conflict',
            'message': str(error),
            'status': 409
        }), 409
    
    @app.errorhandler(422)
    def unprocessable_entity(error):
        return jsonify({
            'error': 'Unprocessable Entity',
            'message': str(error),
            'status': 422
        }), 422
    
    @app.errorhandler(500)
    def internal_error(error):
        return jsonify({
            'error': 'Internal Server Error',
            'message': 'An unexpected error occurred',
            'status': 500
        }), 500
    
    @app.errorhandler(MarshmallowValidationError)
    def validation_error(error):
        return jsonify({
            'error': 'Validation Error',
            'message': error.messages,
            'status': 422
        }), 422
    
    @app.errorhandler(IntegrityError)
    def integrity_error(error):
        return jsonify({
            'error': 'Conflict',
            'message': 'Database constraint violation',
            'status': 409
        }), 409
    
    @app.errorhandler(ValidationError)
    def custom_validation_error(error):
        return jsonify({
            'error': 'Validation Error',
            'message': str(error),
            'status': 422
        }), 422