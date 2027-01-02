const assert=require('node:assert/strict');
const fs=require('node:fs');
const html=fs.readFileSync('index.html','utf8');

function has(value,message){assert.ok(html.includes(value),message||('Missing app contract: '+value));}
has('name="email"','Login email field must exist');
has('name="password"','Login password field must exist');
has("sb.auth.signInWithPassword",'Password login must use Supabase Auth');
has("sb.auth.signUp",'Signup must use Supabase Auth');
has("sb.auth.resetPasswordForEmail",'Password reset must be wired');
has("sb.auth.updateUser({password:x.password})",'Password recovery must save a new password');
has("sb.auth.onAuthStateChange",'Auth state listener must be registered');
has("sb.auth.getSession()",'Existing sessions must be restored after reload');
has("let currentUser=null,currentRole=null,remoteReady=false,activationPromise=null,activationUserId=null",'Auth state must be explicit, not implicit globals');
has("if(activationPromise&&activationUserId===userId)return activationPromise",'Concurrent session events must not load the same profile twice');
has("if(remoteReady&&currentUser?.id===userId)return",'An already loaded session must not reload the whole ERP');
has("if(!pr.data||!pr.data.is_active)throw new Error('الحساب غير مفعل')",'Inactive profiles must be rejected');
has("manager:'مدير رئيسي',accounts:'حسابات',marketing:'تسويق',operations:'تشغيل'",'All four staff roles must be recognized');
has("if(remoteReady&&!['manager','accounts','operations'].includes(currentRole))",'Marketing must remain read-only in the UI');
has('name="pickupTime" type="time" value="19:30" required','Pickup time must be a required time input');
has("موعد البيك أب مطلوب وبصيغة صحيحة",'Booking submission must reject missing or malformed pickup times');
const pickupMigration=fs.readFileSync('supabase/migrations/20270102035000_require_pickup_time_for_new_bookings.sql','utf8');
assert.ok(pickupMigration.includes('alter table public.bookings alter column pickup_time set not null'),'Database must reject bookings without pickup time');
assert.ok(pickupMigration.includes("nullif(btrim(p->>'pickup_time'),'') is null"),'Atomic booking RPC must reject missing pickup time');
has("if(f.dataset.submitting==='1')return",'Duplicate booking submissions must be blocked in the UI');
has("sb.rpc('create_booking_atomic'",'Booking creation must use the atomic database RPC');
has('name="requestId" value="${crypto.randomUUID()}"','Each booking form must carry a unique request idempotency key');
has('request_id:x.requestId','The booking RPC must receive the same idempotency key');
const idempotencyMigration=fs.readFileSync('supabase/migrations/20270102040000_make_booking_creation_idempotent.sql','utf8');
assert.ok(idempotencyMigration.includes('bookings_request_id_uidx'),'Database must enforce unique booking request ids');
assert.ok(idempotencyMigration.includes('pg_advisory_xact_lock(hashtextextended(v_request_id::text,0))'),'Concurrent retries must serialize on the request id');
assert.ok(idempotencyMigration.includes('if found then return v_no; end if;'),'A repeated request must return the existing booking instead of creating another');

has("client_id:null,client_name:null",'Customer name must not be sent or stored from the booking form');
assert.ok(!html.includes("field('اسم العميل','clientName'"),'Customer name field must not be rendered');
has("request_payment_reversal",'Accounts refund requests must use the approval workflow');
has("approve_payment_reversal",'Manager refund approval must be wired');
has("create_reception_dispatch_round_trip",'Reception-aware round-trip dispatch must be wired');
has("approve_reception_aware_dispatch_route_plan",'Route approval must use the guarded RPC');
console.log('SHARM CRUISE auth, session restore, role, booking, and dispatch contract tests passed');

const start=html.indexOf('async function activateSession(session){');
const end=html.indexOf('function roleLabel(r)',start);
assert.ok(start>=0&&end>start,'activateSession function must be present');
const activationSource=html.slice(start,end).trim();
const vm=require('node:vm');
const sandbox={};
vm.createContext(sandbox);
vm.runInContext(`
let currentUser=null,currentRole='manager',remoteReady=false,activationPromise=null,activationUserId=null;
const authStatus={textContent:''};
const authGate={style:{display:'grid'}};
const db={profileName:'Test'};
let loadCount=0;
async function loadRemoteData(){loadCount++;await Promise.resolve();}
function roleLabel(r){return r;}
function render(){}
const document={querySelector:()=>({textContent:'',innerHTML:''})};
${activationSource}
this.activateSession=activateSession;
this.getState=()=>({loadCount,remoteReady,currentUserId:currentUser?.id});
`,sandbox);
(async()=>{
 const session={user:{id:'smoke-user',email:'smoke@example.test'}};
 await Promise.all([sandbox.activateSession(session),sandbox.activateSession(session)]);
 assert.equal(JSON.stringify(sandbox.getState()),JSON.stringify({loadCount:1,remoteReady:true,currentUserId:'smoke-user'}));
 await sandbox.activateSession(session);
 assert.equal(JSON.stringify(sandbox.getState()),JSON.stringify({loadCount:1,remoteReady:true,currentUserId:'smoke-user'}));
 console.log('SHARM CRUISE duplicate session activation runtime test passed');
})().catch(err=>{console.error(err);process.exitCode=1;});
