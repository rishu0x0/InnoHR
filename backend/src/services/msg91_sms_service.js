const axios = require('axios');

// MSG91 Credentials from environment or fallback to development values
const MSG91_AUTH_KEY = process.env.MSG91_AUTH_KEY || process.env.MSG91_API_KEY;
const MSG91_SENDER_ID = process.env.MSG91_SENDER_ID || 'INNOHHR';

// MSG91 API endpoints
const MSG91_API_URL = 'https://api.msg91.com/apiv5/flow';

const sendOtp = async (mobileNumber, otp, countryCode = '91') => {
  try {
    // Validate inputs
    if (!mobileNumber || !otp) {
      return { success: false, message: 'Mobile number and OTP are required' };
    }

    // If API credentials are not configured, log OTP for development
    if (!MSG91_AUTH_KEY) {
      console.warn('[MSG91] AUTH_KEY not configured. OTP logging only.');
      console.log(`\n===================================`);
      console.log(`[MSG91 TEST MODE] SMS to ${countryCode}${mobileNumber}:`);
      console.log(`Your InnoHR OTP is ${otp}`);
      console.log(`This OTP will expire in 10 minutes.`);
      console.log(`===================================\n`);
      return {
        success: true,
        message: 'OTP logged to console (configure MSG91_AUTH_KEY for real SMS)',
        testMode: true
      };
    }

    const fullNumber = `${countryCode}${mobileNumber}`;
    const message = `Your InnoHR OTP is ${otp}. This OTP will expire in 10 minutes.`;

    console.log(`[MSG91] Sending SMS to ${fullNumber}...`);

    try {
      // Try MSG91 REST API with authkey
      const response = await axios.post(
        MSG91_API_URL,
        {
          to: [fullNumber],
          from: MSG91_SENDER_ID,
          message: message,
        },
        {
          headers: {
            'authkey': MSG91_AUTH_KEY,
            'Content-Type': 'application/json',
          },
          timeout: 10000,
        }
      );

      console.log(`[MSG91] Response:`, response.data);

      // Check for success response
      if (response.data && (response.data.type === 'success' || response.data.messages)) {
        console.log(`[MSG91] ✅ SMS sent successfully to ${fullNumber}`);
        return {
          success: true,
          message: 'OTP sent successfully',
          requestId: response.data.request_id || response.data.messages?.[0]?.request_id,
        };
      }

      // Check for API errors
      const errorMsg = response.data?.message || response.data?.messages?.[0]?.error || 'Unknown error';
      console.error(`[MSG91] ❌ SMS sending failed:`, errorMsg);

      return {
        success: false,
        message: `SMS sending failed: ${errorMsg}`,
      };
    } catch (apiError) {
      console.error(`[MSG91] API Error:`, apiError.response?.data || apiError.message);

      // Log detailed error for debugging
      if (apiError.response?.data) {
        console.error('[MSG91] API Response:', JSON.stringify(apiError.response.data, null, 2));
      }

      // In development, still mark as success if OTP is stored
      if (process.env.NODE_ENV !== 'production') {
        console.warn('[MSG91] SMS API failed but OTP is stored in database (dev mode)');
        return {
          success: true,
          message: 'OTP stored (SMS sending failed - check credentials)',
          error: apiError.message
        };
      }

      return {
        success: false,
        message: 'Failed to send SMS. Please try again later.',
      };
    }
  } catch (error) {
    console.error('[MSG91] Unexpected error:', error.message);
    return {
      success: false,
      message: 'An unexpected error occurred. Please try again.',
    };
  }
};

module.exports = {
  sendOtp,
};
