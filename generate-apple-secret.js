const fs = require('fs');
const jwt = require('jsonwebtoken');

// ==== FILL THESE IN ====
const KEY_ID = 'UM7WZGDX94'; // Your Apple Key ID
const TEAM_ID = 'RCGWX9FZ7P'; // Your Apple Developer Team ID
const CLIENT_ID = 'com.jackqcook.snare'; // Your app's Bundle ID (Service ID)
const PATH_TO_P8 = 'AuthKey_UM7WZGDX94.p8'; // Path to your .p8 private key file
// =======================

// Read the private key file
let privateKey;
try {
  privateKey = fs.readFileSync(PATH_TO_P8).toString();
} catch (err) {
  console.error('Failed to read private key file:', err.message);
  process.exit(1);
}

// JWT claims
const jwtOptions = {
  algorithm: 'ES256',
  expiresIn: '180d', // 6 months
  issuer: TEAM_ID,
  audience: 'https://appleid.apple.com',
  subject: CLIENT_ID,
  keyid: KEY_ID
};

let token;
try {
  token = jwt.sign({}, privateKey, jwtOptions);
} catch (err) {
  console.error('Failed to generate JWT:', err.message);
  process.exit(1);
}

console.log('Your Apple Music Developer Token:');
console.log(token);

// Print JWT header and payload for debugging
const [header, payload] = token.split('.');
console.log('\nJWT Header:');
console.log(Buffer.from(header, 'base64url').toString('utf8'));
console.log('\nJWT Payload:');
console.log(Buffer.from(payload, 'base64url').toString('utf8'));