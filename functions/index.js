'use strict';
const {onRequest} = require('firebase-functions/v2/https');
const {defineSecret,defineString,defineInt} = require('firebase-functions/params');
const {initializeApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore} = require('firebase-admin/firestore');
const {analyze,error} = require('./meal');

initializeApp();
const key = defineSecret('GEMINI_API_KEY');
const model = defineString('GEMINI_MODEL',{default:'gemini-3.1-flash-lite'});
const limit = defineInt('DAILY_ANALYSES',{default:10});

async function takeSlot(uid) {
  const db = getFirestore();
  const ref = db.collection('caloraAnalysisQuota').doc(uid);
  const day = new Date().toISOString().slice(0,10);
  return db.runTransaction(async txn=>{
    const entry = (await txn.get(ref)).data();
    const count = entry?.day===day ? entry.count : 0;
    if (count >= limit.value()) return false;
    txn.set(ref,{day,count:count+1});
    return true;
  });
}

async function generate(body) {
  const url = 'https://generativelanguage.googleapis.com/v1beta/models/'+encodeURIComponent(model.value())+':generateContent';
  const response = await fetch(url,{
    method:'POST',
    headers:{'Content-Type':'application/json','x-goog-api-key':key.value()},
    body:JSON.stringify(body),
    signal:AbortSignal.timeout(35000)
  });
  if (!response.ok) throw error(response.status===429?429:502);
  return response.json();
}

exports.analyzeMeal = onRequest({
  region:'europe-west1',secrets:[key],cors:true,timeoutSeconds:55,maxInstances:3
},async (req,res)=>{
  res.set('Cache-Control','no-store');
  if(req.method!=='POST')return res.sendStatus(405);
  if(!req.is('application/json'))return res.sendStatus(415);
  try {
    const token = /^Bearer (\S+)$/.exec(req.get('authorization')||'')?.[1];
    const result = await analyze({input:req.body,token},{
      verify:t=>getAuth().verifyIdToken(t,true),takeSlot,generate
    });
    return res.json(result);
  } catch(e) {
    const status = [400,401,403,415,422,429,502].includes(e.status)?e.status:503;
    return res.status(status).json({error:'analysis_failed'});
  }
});
