from typing import Dict, Any


def paginate_query(query, page: int = 1, per_page: int = 20) -> Dict[str, Any]:
    """
    Phase 3: Pagination utility
    Returns paginated results with metadata
    """
    pagination = query.paginate(page=page, per_page=per_page, error_out=False)
    
    return {
        'items': pagination.items,
        'total': pagination.total,
        'page': pagination.page,
        'per_page': pagination.per_page,
        'pages': pagination.pages,
        'has_next': pagination.has_next,
        'has_prev': pagination.has_prev
    }