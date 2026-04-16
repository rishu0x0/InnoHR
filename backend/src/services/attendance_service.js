const prisma = require('../config/db');
const path = require('path');
const { calculateDistance } = require('../utils/geo_utils');

/**
 * Calculate total hours between punch-in and punch-out
 * @param {Date} punchInTime - Punch in time
 * @param {Date} punchOutTime - Punch out time
 * @returns {Number} Total hours (decimal)
 */
const calculateTotalHours = (punchInTime, punchOutTime) => {
  if (!punchInTime || !punchOutTime) {
    return null;
  }

  const diffMs = punchOutTime.getTime() - punchInTime.getTime();
  const diffHours = diffMs / (1000 * 60 * 60); // Convert milliseconds to hours

  return parseFloat(diffHours.toFixed(2));
};

/**
 * Get start of day (00:00:00) for a given date
 * @param {Date} date - Date object
 * @returns {Date} Start of day
 */
const getStartOfDay = (date) => {
  const startOfDay = new Date(date);
  startOfDay.setHours(0, 0, 0, 0);
  return startOfDay;
};

/**
 * Get end of day (23:59:59) for a given date
 * @param {Date} date - Date object
 * @returns {Date} End of day
 */
const getEndOfDay = (date) => {
  const endOfDay = new Date(date);
  endOfDay.setHours(23, 59, 59, 999);
  return endOfDay;
};

/**
 * Punch in - Create or update attendance record
 * @param {String} workerId - Worker/User ID
 * @param {String} siteId - Site ID
 * @param {Number} latitude - Latitude
 * @param {Number} longitude - Longitude
 * @param {String} selfieUrl - Selfie image URL
 * @returns {Object} Attendance record
 */
const punchIn = async (workerId, siteId, latitude, longitude, selfieUrl) => {
  try {
    // Ensure site exists before proceeding to avoid FK violations
    // Skip validation if siteId is null/undefined (for admin users)
    if (siteId) {
      const site = await prisma.site.findUnique({
        where: { id: siteId },
      });

      if (!site) {
        return {
          success: false,
          message: 'Site not found',
        };
      }

      // Geo-fencing Validation
      if (site.latitude && site.longitude && latitude && longitude) {
        const distance = calculateDistance(
          parseFloat(latitude), 
          parseFloat(longitude), 
          parseFloat(site.latitude), 
          parseFloat(site.longitude)
        );
        
        if (distance > 500) {
          return {
            success: false,
            message: `Geofence Error: You must be within 500m of the site to punch in. You are ${Math.round(distance)} meters away.`,
          };
        }
      }
    }

    // Get current date (start of day)
    const today = new Date();
    const date = getStartOfDay(today);
    const punchInTime = new Date();

    // Create new attendance staging record for this punch-in
    const attendance = await prisma.attendanceStg.create({
      data: {
        worker_id: workerId,
        site_id: siteId,
        punch_in_time: punchInTime,
        punch_in_latitude: latitude,
        punch_in_longitude: longitude,
        punch_in_selfie_url: selfieUrl,
      },
    });

    return {
      success: true,
      message: 'Punch in successful',
      attendance: attendance,
    };
  } catch (error) {
    console.error('Error in punchIn:', error);
    throw error;
  }
};

/**
 * Punch out - Update attendance record
 * @param {String} workerId - Worker/User ID
 * @param {Number} latitude - Latitude
 * @param {Number} longitude - Longitude
 * @param {String} selfieUrl - Selfie image URL
 * @returns {Object} Attendance record
 */
const punchOut = async (workerId, latitude, longitude, selfieUrl) => {
  try {
    // Get current date (start of day)
    const today = new Date();
    const date = getStartOfDay(today);
    const punchOutTime = new Date();

    // Find the latest open punch-in record for this worker today (no punch out yet)
    const openPunch = await prisma.attendanceStg.findFirst({
      where: {
        worker_id: workerId,
        punch_in_time: {
          gte: date, // start of today
        },
        punch_out_time: null,
      },
      orderBy: {
        punch_in_time: 'desc',
      },
    });

    if (!openPunch) {
      return {
        success: false,
        message: 'No open punch-in record found. Please punch in first.',
      };
    }

    // Geo-fencing Validation
    if (openPunch.site_id) {
      const site = await prisma.site.findUnique({
        where: { id: openPunch.site_id },
      });

      if (site && site.latitude && site.longitude && latitude && longitude) {
        const distance = calculateDistance(
          parseFloat(latitude), 
          parseFloat(longitude), 
          parseFloat(site.latitude), 
          parseFloat(site.longitude)
        );
        
        if (distance > 500) {
          return {
            success: false,
            message: `Geofence Error: You must be within 500m of the site to punch out. You are ${Math.round(distance)} meters away.`,
          };
        }
      }
    }

    // Calculate total hours for this shift
    const totalHours = calculateTotalHours(openPunch.punch_in_time, punchOutTime);

    // Update the staging record
    const updatedAttendance = await prisma.attendanceStg.update({
      where: {
        id: openPunch.id,
      },
      data: {
        punch_out_time: punchOutTime,
        punch_out_latitude: latitude,
        punch_out_longitude: longitude,
        punch_out_selfie_url: selfieUrl,
        total_hours: totalHours,
      },
    });

    // --- AGGREGATION LOGIC ---
    // Fetch all staging records for this worker today to aggregate
    const todaysPunches = await prisma.attendanceStg.findMany({
      where: {
        worker_id: workerId,
        punch_in_time: {
          gte: date,
          lte: getEndOfDay(today),
        },
      },
      orderBy: {
        punch_in_time: 'asc',
      },
    });

    if (todaysPunches.length > 0) {
      const firstPunchIn = todaysPunches[0].punch_in_time;
      // Get the last punch out time if it exists
      const completedPunches = todaysPunches.filter(p => p.punch_out_time !== null);
      let lastPunchOut = null;
      if (completedPunches.length > 0) {
          lastPunchOut = completedPunches[completedPunches.length - 1].punch_out_time;
      }
      
      // Sum all numeric 'total_hours' casting safely
      const totalDailyHours = todaysPunches.reduce((sum, p) => {
        return sum + (p.total_hours ? parseFloat(p.total_hours) : 0);
      }, 0);

      // Upsert into AttendanceMaster
      await prisma.attendanceMaster.upsert({
        where: {
          worker_id_date: {
            worker_id: workerId,
            date: date,
          },
        },
        update: {
          first_punch_in_time: firstPunchIn,
          last_punch_out_time: lastPunchOut,
          total_hours: totalDailyHours > 0 ? totalDailyHours : null,
          site_id: openPunch.site_id, // Ensure we track the latest site or main site
        },
        create: {
          worker_id: workerId,
          site_id: openPunch.site_id,
          date: date,
          first_punch_in_time: firstPunchIn,
          last_punch_out_time: lastPunchOut,
          total_hours: totalDailyHours > 0 ? totalDailyHours : null,
        },
      });
    }

    return {
      success: true,
      message: 'Punch out successful',
      attendance: updatedAttendance,
    };
  } catch (error) {
    console.error('Error in punchOut:', error);
    throw error;
  }
};

/**
 * Get attendance records for a user within date range
 * @param {String} workerId - Worker/User ID
 * @param {Date} startDate - Start date
 * @param {Date} endDate - End date
 * @returns {Array} Array of attendance records
 */
const getAttendanceRecords = async (workerId, startDate, endDate) => {
  try {
    const start = getStartOfDay(startDate);
    const end = getEndOfDay(endDate);

    const rawRecords = await prisma.attendanceMaster.findMany({
      where: {
        worker_id: workerId,
        date: {
          gte: start,
          lte: end,
        },
      },
      orderBy: {
        date: 'desc',
      },
    });

    // Map to keep frontend compatibility
    const records = rawRecords.map(record => ({
      ...record,
      punch_in_time: record.first_punch_in_time,
      punch_out_time: record.last_punch_out_time,
    }));

    return {
      success: true,
      records: records,
      count: records.length,
    };
  } catch (error) {
    console.error('Error in getAttendanceRecords:', error);
    throw error;
  }
};

/**
 * Get today's punch status for a worker
 * @param {String} workerId
 * @returns {Object} Status info
 */
const getTodayStatus = async (workerId) => {
  try {
    const today = new Date();
    const date = getStartOfDay(today);

    // Find the master record for today's overall summary
    const master = await prisma.attendanceMaster.findUnique({
      where: {
        worker_id_date: {
          worker_id: workerId,
          date,
        },
      },
    });

    // Find if there is an ongoing open punch (meaning they are currently punched in, not out)
    const openPunch = await prisma.attendanceStg.findFirst({
      where: {
        worker_id: workerId,
        punch_in_time: {
          gte: date,
        },
        punch_out_time: null,
      },
    });

    if (!master && !openPunch) {
      return {
        success: true,
        status: {
          has_punched_in: false,
          has_punched_out: false,
          punch_in_time: null,
          punch_out_time: null,
        },
      };
    }

    return {
      success: true,
      status: {
        has_punched_in: !!master?.first_punch_in_time || !!openPunch,
        // If there's no open punch, but they have a master record with a punch out, they are considered punched out.
        // If there's an open punch, they have NOT punched out of their current shift.
        has_punched_out: !openPunch && !!master?.last_punch_out_time, 
        punch_in_time: master?.first_punch_in_time || openPunch?.punch_in_time,
        punch_out_time: master?.last_punch_out_time,
      },
    };
  } catch (error) {
    console.error('Error in getTodayStatus:', error);
    throw error;
  }
};

/**
 * Get filtered attendance records
 * @param {String} siteId - Site ID
 * @param {String|Array} workerIds - Worker ID(s) - can be 'all', 'myself', or specific IDs
 * @param {Date} startDate - Start date
 * @param {Date} endDate - End date
 * @param {String} requestingUserId - ID of user making the request
 * @returns {Array} Filtered attendance records
 */
const getFilteredAttendance = async (siteId, workerIds, startDate, endDate, requestingUserId) => {
  try {
    const start = getStartOfDay(startDate);
    const end = getEndOfDay(endDate);

    let whereClause = {
      site_id: siteId,
      date: {
        gte: start,
        lte: end,
      },
    };

    // Handle worker filter
    if (workerIds === 'all') {
      // Get all workers for this site
      const siteAssignments = await prisma.siteUserAssignment.findMany({
        where: { site_id: siteId },
        select: { user_id: true },
      });
      const allWorkerIds = siteAssignments.map(a => a.user_id);
      whereClause.worker_id = { in: allWorkerIds };
    } else if (workerIds === 'myself') {
      // Filter by requesting user
      whereClause.worker_id = requestingUserId;
    } else if (Array.isArray(workerIds)) {
      // Multiple specific workers
      whereClause.worker_id = { in: workerIds };
    } else {
      // Single specific worker
      whereClause.worker_id = workerIds;
    }

    const records = await prisma.attendanceMaster.findMany({
      where: whereClause,
      include: {
        worker: {
          select: {
            id: true,
            full_name: true,
            role: true,
          },
        },
        site: {
          select: {
            id: true,
            name: true,
            code: true,
          },
        },
      },
      orderBy: {
        date: 'desc',
      },
    });

    return {
      success: true,
      records: records.map(record => ({
        id: record.id,
        worker_id: record.worker_id,
        worker_name: record.worker?.full_name,
        worker_role: record.worker?.role,
        site_id: record.site_id,
        site_name: record.site?.name,
        site_code: record.site?.code,
        date: record.date,
        punch_in_time: record.first_punch_in_time,
        punch_out_time: record.last_punch_out_time,
        total_hours: record.total_hours,
        created_at: record.created_at,
        updated_at: record.updated_at,
        // Master table doesn't have lat/long or selfies anymore.
        // Return null for those to not break existing frontend structures.
        punch_in_latitude: null,
        punch_in_longitude: null,
        punch_in_selfie_url: null,
        punch_out_latitude: null,
        punch_out_longitude: null,
        punch_out_selfie_url: null,
      })),
      count: records.length,
    };
  } catch (error) {
    console.error('Error in getFilteredAttendance:', error);
    throw error;
  }
};

/**
 * Security Helper: Verify if a user is allowed to act as a proxy for another worker
 */
const verifyProxyAccess = async (reqUserId, reqUserRole, targetWorkerId) => {
  if (reqUserRole === 'admin') return true;
  if (reqUserRole !== 'site_coordinator') return false;

  const coordinatorSites = await prisma.siteUserAssignment.findMany({
    where: { user_id: reqUserId, assigned_role: 'sitecoordinator' },
    select: { site_id: true }
  });
  const coordinatorSiteIds = coordinatorSites.map(s => s.site_id);

  const workerSites = await prisma.siteUserAssignment.findMany({
    where: { user_id: targetWorkerId, assigned_role: 'worker' },
    select: { site_id: true }
  });
  const workerSiteIds = workerSites.map(s => s.site_id);

  // Check if they share any site
  return workerSiteIds.some(id => coordinatorSiteIds.includes(id));
};

module.exports = {
  punchIn,
  punchOut,
  getAttendanceRecords,
  getTodayStatus,
  calculateTotalHours,
  getFilteredAttendance,
  verifyProxyAccess,
};
