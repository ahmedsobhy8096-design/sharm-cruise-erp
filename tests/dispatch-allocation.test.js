// Pure unit tests for the dispatch capacity allocator in index.html.
const assert = require('node:assert/strict');
function allocate(bookings, vehicles) {
 const active=vehicles.filter(v=>v.active&&Number.isInteger(Number(v.capacity))&&Number(v.capacity)>0).sort((a,b)=>Number(b.capacity)-Number(a.capacity));
 if(!active.length)throw new Error('no active vehicles');
 const sorted=bookings.slice().sort((a,b)=>Number(b.paxTotal||0)-Number(a.paxTotal||0)||String(a.pickupTime).localeCompare(String(b.pickupTime))||Number(a.bookingNo)-Number(b.bookingNo));
 const groups=[];
 for(const booking of sorted){
  const pax=Number(booking.paxTotal||0);if(pax<1)throw new Error('invalid passenger count');
  let group=groups.filter(x=>x.pax+pax<=Number(x.vehicle.capacity)).sort((a,b)=>(a.vehicle.capacity-a.pax-pax)-(b.vehicle.capacity-b.pax-pax))[0];
  if(!group){const used=new Set(groups.map(x=>x.vehicle.id));const vehicle=active.filter(x=>!used.has(x.id)&&Number(x.capacity)>=pax).sort((a,b)=>Number(a.capacity)-Number(b.capacity))[0];if(!vehicle)throw new Error('capacity exceeded');group={vehicle,pax:0,bookings:[]};groups.push(group);}
  group.pax+=pax;group.bookings.push(booking);
 }
 groups.forEach(g=>g.bookings.sort((a,b)=>String(a.pickupTime).localeCompare(String(b.pickupTime))||Number(a.bookingNo)-Number(b.bookingNo)));
 if(groups.length>20)throw new Error('too many groups');
 return groups;
}
const vehicles=[{id:'v1',capacity:8,active:true},{id:'v2',capacity:12,active:true},{id:'v3',capacity:20,active:false}];
const groups=allocate([{bookingNo:1,paxTotal:7,pickupTime:'09:30'},{bookingNo:2,paxTotal:5,pickupTime:'09:00'},{bookingNo:3,paxTotal:3,pickupTime:'08:30'},{bookingNo:4,paxTotal:4,pickupTime:'09:15'}],vehicles);
assert.equal(groups.length,2);
assert.ok(groups.every(g=>g.pax<=g.vehicle.capacity));
assert.deepEqual(groups.flatMap(g=>g.bookings.map(b=>b.bookingNo)).sort(),[1,2,3,4]);
assert.deepEqual(groups.flatMap(g=>g.bookings).filter(b=>b.bookingNo===3).map(b=>b.bookingNo),[3]);
assert.throws(()=>allocate([{bookingNo:9,paxTotal:13,pickupTime:'09:00'}],vehicles),/capacity exceeded/);
assert.throws(()=>allocate([{bookingNo:10,paxTotal:1,pickupTime:'09:00'}],[]),/no active vehicles/);
assert.throws(()=>allocate([{bookingNo:11,paxTotal:0,pickupTime:'09:00'}],vehicles),/invalid passenger count/);
console.log('dispatch allocation tests passed');
