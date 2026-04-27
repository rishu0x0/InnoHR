const { sendError } = require('../utils/response');

/**
 * Role-based authorization middleware.
 * Usage: requireRole('admin', 'ee')  — allows only admin and ee roles.
 * Must be placed AFTER authMiddleware so that req.user is populated.
 *
 * @param  {...String} allowedRoles - One or more role strings
 * @returns Express middleware function
 */
const requireRole = (...allowedRoles) => {
  return (req, res, next) => {
    if (!req.user || !req.user.role) {
      return sendError(res, 'Authentication required', 401);
    }

    const userRole = req.user.role.toLowerCase().trim();

    if (!allowedRoles.includes(userRole)) {
      return sendError(
        res,
        `Access denied. Required role(s): ${allowedRoles.join(', ')}`,
        403
      );
    }

    next();
  };
};

module.exports = { requireRole };
