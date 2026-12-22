import {PGlite} from "@electric-sql/pglite";
import fs from "node:fs";
import assert from "node:assert/strict";
const db=new PGlite();
await db.exec(`create role service_role; create role anon; create role authenticated; create schema auth;
create table auth.users(id uuid primary key,email_confirmed_at timestamptz,banned_until timestamptz);
create function auth.uid() returns uuid language sql as $$ select current_setting('request.jwt.claim.sub')::uuid $$;
insert into auth.users select gen_random_uuid(),now(),null from generate_series(1,2);`);
await db.exec(fs.readFileSync("supabase/migrations/202612220001_quiz.sql","utf8"));
await db.exec(fs.readFileSync("supabase/migrations/202612220002_inbox.sql","utf8")); const [a,b]=(await db.query("select id from auth.users")).rows;
async function login(u){
await db.exec(`set role authenticated; set request.jwt.claim.sub='${u.id}'`);
return (await db.query("select quiz_enter() as data")).rows[0].data;
}
await db.exec("set role anon");await assert.rejects(db.query("select quiz_enter()"));
const x=await login(a),y=await login(b);
await assert.rejects(db.query("select * from quiz_private.reports"));
const src="a".repeat(86),dst="b".repeat(86);
async function sync(u,addr){return (await db.query("select quiz_sync($1,$2) as record",[u.player,addr])).rows;}
const send={op:"send",id:"c".repeat(32),from:src,to:dst,box:"hidden"};
async function deliver(who,packet){return (await db.query("select quiz_deliver($1,$2) as record",[who.player,JSON.stringify(packet)])).rows[0].record;}
await assert.rejects(sync(x,src));
await db.exec("set role service_role");
await sync(x,src);await sync(y,dst);
await assert.rejects(sync(x,dst));
assert.equal(await deliver(y,send),null);
assert.equal((await deliver(x,send)).message.box,"hidden");
assert.equal((await sync(y,dst)).length,1);
assert.equal((await deliver(y,{...send,from:dst,to:src,op:"read"})).receipt.op,"read");
assert.equal((await deliver(x,{...send,op:"undo",box:"retracted"})).message.box,"retracted");
await login(b);
await db.query("select quiz_dm_moderate($1,'content')",[src]);
await db.query("select quiz_moderate($1)",[x.player]);
assert.deepEqual((await login(a)).blocked,[y.player]);
assert.deepEqual((await login(b)).blocked,[x.player]);
await db.exec("set role service_role"); assert.equal(await deliver(x,{...send,id:"f".repeat(32)}),null);assert.equal((await sync(y,dst)).length,0);await login(b);await db.query("select quiz_delete_me()");
await assert.rejects(db.query("select quiz_enter()"));
assert.deepEqual((await login(a)).blocked,[]);
await db.exec("reset role");
assert.equal((await db.query("select * from quiz_private.reports")).rows.length,0);
assert.equal((await db.query("select * from quiz_private.letters")).rows.length,0);console.log("PASS inbox, receipts, retract, PostgreSQL role isolation, block, report, account deletion, cascade and revoked membership");
await db.close();


