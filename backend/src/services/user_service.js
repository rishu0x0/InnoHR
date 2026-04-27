const prisma = require('../config/db');

/**
 * Get all users (workers and coordinators) assigned to a specific site
 * @param {String} siteId - Site ID
 * @returns {Array} Array of users
 */
const getUsersBySite = async (siteId) => {
    try {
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
                role: assignment.assigned_role === 'sitecoordinator' ? 'site_coordinator' : assignment.assigned_role,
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
        const assignedUserIds = await prisma.siteUserAssignment.findMany({
            select: {
                user_id: true,
            },
        });

        const assignedIds = assignedUserIds.map(assignment => assignment.user_id);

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
        const assignedCoordinatorIds = await prisma.siteUserAssignment.findMany({
            where: {
                assigned_role: 'sitecoordinator',
            },
            select: {
                user_id: true,
            },
        });

        const assignedIds = assignedCoordinatorIds.map(a => a.user_id);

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

        // Check if this coordinator is the only one on any of their assigned sites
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
                const site = await prisma.site.findUnique({
                    where: { id: assignment.site_id },
                    select: { name: true },
                });
                throw new Error(`Cannot demote: ${site?.name ?? 'This site'} requires at least one coordinator.`);
            }
        }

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

/**
 * Get all DEEs not assigned to a specific site
 * @param {String|null} siteId - Optional site ID to filter against
 * @returns {Array} Array of unassigned DEEs
 */
const getUnassignedDees = async (siteId = null) => {
    try {
        let excludedIds = [];

        if (siteId) {
            // Get DEE IDs already assigned to this specific site
            const assignedDees = await prisma.siteDeeMap.findMany({
                where: { site_id: siteId },
                select: { dee_id: true },
            });
            excludedIds = assignedDees.map(a => a.dee_id);
        }

        const dees = await prisma.users.findMany({
            where: {
                role: 'dee',
                id: { notIn: excludedIds },
            },
            select: {
                id: true,
                full_name: true,
                mobile_number: true,
                role: true,
                office: true,
            },
            orderBy: { full_name: 'asc' },
        });

        return dees;
    } catch (error) {
        console.error('Error in getUnassignedDees:', error);
        throw error;
    }
};

/**
 * Get all AEs not assigned to a specific site
 * @param {String|null} siteId - Optional site ID to filter against
 * @returns {Array} Array of unassigned AEs
 */
const getUnassignedAes = async (siteId = null) => {
    try {
        let excludedIds = [];

        if (siteId) {
            const assignedAes = await prisma.siteAeMap.findMany({
                where: { site_id: siteId },
                select: { ae_id: true },
            });
            excludedIds = assignedAes.map(a => a.ae_id);
        }

        const aes = await prisma.users.findMany({
            where: {
                role: 'ae',
                id: { notIn: excludedIds },
            },
            select: {
                id: true,
                full_name: true,
                mobile_number: true,
                role: true,
                office: true,
            },
            orderBy: { full_name: 'asc' },
        });

        return aes;
    } catch (error) {
        console.error('Error in getUnassignedAes:', error);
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
    getUnassignedDees,
    getUnassignedAes,
};
