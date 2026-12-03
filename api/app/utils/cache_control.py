import hashlib
from functools import wraps

from flask import request

# Cache-Control headers configuration
CACHE_CONFIG = {
    "/v1/products/": {"max-age": 60, "public": True},
    "/v1/customers/": {"max-age": 120, "public": True},
}


def cache_control(max_age: int = 0, public: bool = False):
    """
    Phase 2: Cacheability decorator with configurable max-age
    """

    def decorator(f):
        @wraps(f)
        def decorated_function(*args, **kwargs):
            rv = f(*args, **kwargs)

            if isinstance(rv, tuple):
                response, status_code = rv
            else:
                response = rv
                status_code = 200

            # Set cache headers
            if max_age > 0:
                cache_header = (
                    f"public, max-age={max_age}"
                    if public
                    else f"must-revalidate, max-age={max_age}"
                )
                response.headers["Cache-Control"] = cache_header
                response.headers["ETag"] = hashlib.md5(
                    request.path.encode()
                ).hexdigest()

            # Only cache successful responses
            if status_code not in (200, 201, 204, 206):
                response.headers["Cache-Control"] = (
                    "no-store, no-cache, must-revalidate"
                )

            return (response, status_code) if isinstance(rv, tuple) else response

        return decorated_function

    return decorator


def check_cache_etag(f):
    """
    Check If-None-Match header and return 304 Not Modified if appropriate
    """

    @wraps(f)
    def decorated_function(*args, **kwargs):
        etag = request.headers.get("If-None-Match")

        # Generate current ETag
        current_etag = hashlib.md5(request.path.encode()).hexdigest()

        if etag == current_etag:
            return "", 304

        return f(*args, **kwargs)

    return decorated_function


def rate_limit(key_func=None, limit: int = 100, window: int = 3600):
    """
    Simple rate limiting based on client IP or key function
    Phase 2: Rate limiting support
    """

    def decorator(f):
        @wraps(f)
        def decorated_function(*args, **kwargs):
            if not key_func:
                key_func = lambda: request.remote_addr

            key = key_func()
            # In production, this would use Redis or similar
            # For now, just a placeholder that returns success
            return f(*args, **kwargs)

        return decorated_function

    return decorator
