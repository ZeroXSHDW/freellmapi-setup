from flask import jsonify

def register_error_handlers(app):
    @app.errorhandler(400)
    def bad_request(e):
        return jsonify({
            'error': {
                'code': 'BadRequest',
                'message': str(e)
            }
        }), 400

    @app.errorhandler(401)
    def unauthorized(e):
        return jsonify({
            'error': {
                'code': 'Unauthorized',
                'message': 'Authentication required'
            }
        }), 401

    @app.errorhandler(403)
    def forbidden(e):
        return jsonify({
            'error': {
                'code': 'Forbidden',
                'message': 'Access denied'
            }
        }), 403

    @app.errorhandler(404)
    def not_found(e):
        return jsonify({
            'error': {
                'code': 'NotFound',
                'message': 'Resource not found'
            }
        }), 404

    @app.errorhandler(409)
    def conflict(e):
        return jsonify({
            'error': {
                'code': 'Conflict',
                'message': str(e)
            }
        }), 409

    @app.errorhandler(422)
    def unprocessable_entity(e):
        return jsonify({
            'error': {
                'code': 'UnprocessableEntity',
                'message': str(e)
            }
        }), 422

    @app.errorhandler(500)
    def internal_server_error(e):
        return jsonify({
            'error': {
                'code': 'InternalError',
                'message': 'An unexpected error occurred'
            }
        }), 500