const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const html = fs.readFileSync('index.html', 'utf8');
const start = html.indexOf('function allocateDispatchGroups(');
assert.notEqual(start, -1, 'allocator must exist in index.html');
const brace = html.indexOf('{', start);
let depth = 0, end = -1;
for (let i = brace; i < html.length; i++) {
  if (html[i] === '{') depth++;
  else if (html[i] === '}' && --depth === 0) { end = i + 1; break; }
}
assert.ok(end > brace, 'allocator function must have balanced braces');
const sandbox = {};
vm.runInNewContext(html.slice(start, end) + '; this.allocateDispatchGroups = allocateDispatchGroups;', sandbox);
const allocate = sandbox.allocateDispatchGroups;
const vehicles = [{id:'v1',capacity:8},{id:'v2',capacity:12},{id:'v3',capacity:20}];
const bookings = [
 {bookingNo:1,paxTotal:7,pickupTime:'09:30'},
 {bookingNo:2,paxTotal:5,pickupTime:'09:00'},
 {bookingNo:3,paxTotal:3,pickupTime:'08:30'},
 {bookingNo:4,paxTotal:4,pickupTime:'09:15'}
];
const activeVehicles = vehicles.filter(v => v.capacity > 0 && v.id !== 'v3');
const groups = allocate(bookings, activeVehicles);
assert.equal(groups.length, 2);
assert.ok(groups.every(g => g.pax <= g.vehicle.capacity));
assert.deepEqual(JSON.parse(JSON.stringify(groups.flatMap(g => g.bookings.map(b => b.bookingNo)).sort((a,b)=>a-b))), [1,2,3,4]);
assert.ok(groups.every(g => g.bookings.every((b,i,a) => i===0 || a[i-1].pickupTime <= b.pickupTime)));
assert.throws(() => allocate([{bookingNo:9,paxTotal:13,pickupTime:'09:00'}], activeVehicles), /السعة المتاحة لا تكفي/);
assert.throws(() => allocate([{bookingNo:11,paxTotal:0,pickupTime:'09:00'}], activeVehicles), /عدد ركاب غير صحيح/);
const manyVehicles = Array.from({length:21}, (_,i)=>({id:'x'+i,capacity:1}));
const manyBookings = manyVehicles.map((v,i)=>({bookingNo:i+1,paxTotal:1,pickupTime:'09:00'}));
assert.throws(() => allocate(manyBookings, manyVehicles), /تجاوز الحد الآمن/);
console.log('dispatch allocation tests passed');
