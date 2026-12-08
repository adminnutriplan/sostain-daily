// node scripts/generate-vapid.mjs  -> cetak pasangan kunci VAPID (tanpa dependensi)
import { generateKeyPairSync } from 'node:crypto';
const { publicKey, privateKey } = generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
const pub = publicKey.export({ format: 'jwk' }), prv = privateKey.export({ format: 'jwk' });
const b = (s) => s;
const pubRaw = Buffer.concat([Buffer.from([4]), Buffer.from(pub.x, 'base64url'), Buffer.from(pub.y, 'base64url')]).toString('base64url');
console.log('VAPID_PUBLIC_KEY=' + pubRaw);
console.log('VAPID_PRIVATE_KEY=' + prv.d);
console.log('\nPublic key -> config.js. Private key -> secret Edge Function (jangan dibagikan).');
