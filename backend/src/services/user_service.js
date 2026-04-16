const prisma = require('../config/db');

/**
 * Get all users (workers and coordinators) assigned to a specific site
 * @param {String} siteId - Site ID
 * @returns {Array} Array of users
 */
const getUsersBySite = async (siteId) => {
    try {
        // Get all user assignments for this site
        const siteAssignments = await prisma.siteUserAssignment.findMany({
            where: {
                site_id: siteId,
            },
            include: {
                user: {
                    select: {
                        id: true,
                        full_name: true,
                        role: true,
                        mobile_number: true,
                    },
                },
            },
        });

        // Extract and format user data - return ALL users (workers + coordinators)
        const users = siteAssignments
            .map((assignment) => ({
                id: assignment.user.id,
                name: assignment.user.full_name,
                role: assignment.user.role,
                mobile_number: assignment.user.mobile_number,
            }));

        return users;
    } catch (error) {
        console.error('Error in getUsersBySite:', error);
        throw error;
    }
};

/**
 * Get all workers who are not assigned to any site
 * @returns {Array} Array of unassigned workers
 */
const getUnassignedWorkers = async () => {
    try {
        // First, get all user IDs that have site assignments
        const assignedUserIds = await prisma.siteUserAssignment.findMany({
            select: {
                user_id: true,
            },
        });

        const assignedIds = assignedUserIds.map(assignment => assignment.user_id);

        // Get all users with role 'worker' who are NOT in the assigned list
        const unassignedWorkers = await prisma.users.findMany({
            where: {
                role: 'worker',
                id: {
                    notIn: assignedIds,
                },
            },
            select: {
                id: true,
                full_name: true,
                mobile_number: true,
                role: true,
            },
            orderBy: {
                full_name: 'asc',
            },
        });

        return unassignedWorkers;
    } catch (error) {
        console.error('Error in getUnassignedWorkers:', error);
        throw error;
    }
};

/**
 * Get all users with role 'site_coordinator'
 * @returns {Array} Array of site coordinators
 */
const getSiteCoordinators = async () => {
    try {
        const coordinators = await prisma.users.findMany({
            where: {
                role: 'site_coordinator',
            },
            select: {
                id: true,
                full_name: true,
                mobile_number: true,
                role: true,
            },
            orderBy: {
                full_name: 'asc',
            },
        });

        return coordinators;
    } catch (error) {
        console.error('Error in getSiteCoordinators:', error);
        throw error;
    }
};

/**
 * Get site coordinators who are NOT assigned to any site
 * @returns {Array} Array of unassigned site coordinators
 */
const getUnassignedCoordinators = async () => {
    try {
        // Get IDs of coordinators who already have a site assignment
        const assignedCoordinatorIds = await prisma.siteUserAssignment.findMany({
            where: {
                assigned_role: 'sitecoordinator',
            },
            select: {
                user_id: true,
            },
        });

        const assignedIds = assignedCoordinatorIds.map(a => a.user_id);

        // Get all site_coordinators NOT in the assigned list
        const unassignedCoordinators = await prisma.users.findMany({
            where: {
                role: 'site_coordinator',
                id: {
                    notIn: assignedIds,
                },
            },
            select: {
                id: true,
                full_name: true,
                mobile_number: true,
                role: true,
            },
            orderBy: {
                full_name: 'asc',
            },
        });

        return unassignedCoordinators;
    } catch (error) {
        console.error('Error in getUnassignedCoordinators:', error);
        throw error;
    }
};

/**
 * Get current site assignment for a specific user
 * @param {String} userId - User ID
 * @returns {Object|null} Assignment with site details or null if no assignment
 */
const getMyCurrentSiteAssignment = async (userId) => {
    try {
        // Find the site assignment for this user
        const assignment = await prisma.siteUserAssignment.findFirst({
            where: {
                user_id: userId,
            },
            include: {
                site: {
                    select: {
                        id: true,
                        name: true,
                        code: true,
                    },
                },
            },
        });

        if (!assignment) {
            return null;
        }

        return {
            id: assignment.id,
            site_id: assignment.site.id,
            site_name: assignment.site.name,
            site_code: assignment.site.code,
            assigned_role: assignment.assigned_role,
            assigned_at: assignment.assigned_at,
        };
    } catch (error) {
        console.error('Error in getMyCurrentSiteAssignment:', error);
        throw error;
    }
};

/**
 * Promote a worker to site coordinator
 * Only changes the role — keeps the user assigned to their current site
 * @param {String} userId - User ID
 * @returns {Object} Promoted user
 */
const promoteUser = async (userId) => {
    try {
        // 1. Confirm user exists and role='worker'
        const user = await prisma.users.findUnique({
            where: { id: userId },
            select: { role: true }
        });

        if (!user) {
            throw new Error('User not found.');
        }

        if (user.role !== 'worker') {
            throw new Error('User is not a worker.');
        }

        // 2. Update role -> 'site_coordinator'
        const updatedUser = await prisma.users.update({
            where: { id: userId },
            data: { role: 'site_coordinator' },
            select: {
                id: true,
                full_name: true,
                mobile_number: true,
                role: true
            }
        });

        // 3. Update assigned_role in site_user_assignments (if assigned)
        await prisma.siteUserAssignment.updateMany({
            where: { user_id: userId, assigned_role: 'worker' },
            data: { assigned_role: 'sitecoordinator' }
        });

        return updatedUser;
    } catch (error) {
        console.error('Error in promoteUser:', error);
        throw error;
    }
};

/**
 * Demote a site coordinator back to worker
 * Only changes the role — keeps the user assigned to their current site
 * @param {String} userId - User ID
 * @returns {Object} Demoted user
 */
const demoteUser = async (userId) => {
    try {
        // 1. Confirm user exists and role='site_coordinator'
        const user = await prisma.users.findUnique({
            where: { id: userId },
            select: { role: true }
        });

        if (!user) {
            throw new Error('User not found.');
        }

        if (user.role !== 'site_coordinator') {
            throw new Error('User is not a site coordinator.');
        }

        // 2. Check if this coordinator is the only one on any of their assigned sites
        const assignments = await prisma.siteUserAssignment.findMany({
            where: { user_id: userId, assigned_role: 'sitecoordinator' },
            select: { site_id: true },
        });

        for (const assignment of assignments) {
            const coordinatorCount = await prisma.siteUserAssignment.count({
                where: {
                    site_id: assignment.site_id,
                    assigned_role: 'sitecoordinator',
                },
            });

            if (coordinatorCount <= 1) {
                // Get site name for the error message
                const site = await prisma.site.findUnique({
                    where: { id: assignment.site_id },
                    select: { name: true },
                });
                throw new Error(`Cannot demote: ${site?.name ?? 'This site'} requires at least one coordinator.`);
            }
        }

        // 3. Update role -> 'worker'
        const updatedUser = await prisma.users.update({
            where: { id: userId },
            data: { role: 'worker' },
            select: {
                id: true,
                full_name: true,
                mobile_number: true,
                role: true
            }
        });

        // 4. Update assigned_role in site_user_assignments (if assigned)
        await prisma.siteUserAssignment.updateMany({
            where: { user_id: userId, assigned_role: 'sitecoordinator' },
            data: { assigned_role: 'worker' }
        });

        return updatedUser;
    } catch (error) {
        console.error('Error in demoteUser:', error);
        throw error;
    }
};

module.exports = {
    getUsersBySite,
    getUnassignedWorkers,
    getSiteCoordinators,
    getUnassignedCoordinators,
    getMyCurrentSiteAssignment,
    promoteUser,
    demoteUser,
};
