'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {analyze} = require('../meal');
const item={name:'Elma',grams:150,kcal:78,protein:0.4,carbs:20.7,fat:0.3};
const request={token:'test',input:{image:Buffer.from('ffd8ffe000104a464946000101','hex').toString('base64'),lang:'tr'}};
const candidate=items=>({candidates:[{content:{parts:[{text:JSON.stringify({items})}]}}]});
const deps={verify:async()=>({uid:'local',email_verified:true}),takeSlot:async()=>true,
  generate:async body=>{
    assert.match(body.contents[0].parts[0].text,/Turkish/);
    assert.equal(body.contents[0].parts[1].inlineData.mimeType,'image/jpeg');
    return candidate([item]);
  }};
test('returns validated estimates and accepts empty plates',async()=>{
  assert.deepEqual(await analyze(request,deps),{items:[item]});
  assert.deepEqual(await analyze(request,{...deps,generate:async()=>candidate([])}),{items:[]});
});
test('protects paid requests and rejects missing photos before inference',async()=>{
  const guard={...deps,generate:()=>assert.fail('unexpected model call')};
  await assert.rejects(analyze({},guard),{status:401});
  await assert.rejects(analyze(request,{...guard,verify:async()=>({})}),{status:403});
  await assert.rejects(analyze({...request,input:{}},guard),{status:400});
  await assert.rejects(analyze(request,{...guard,takeSlot:async()=>false}),{status:429});
});
test('rejects impossible calories, negative weight and bad model output',async()=>{
  for(const value of [{...item,kcal:9999},{...item,grams:-1},{...item,fat:'4'}]){
    await assert.rejects(analyze(request,{...deps,generate:async()=>candidate([value])}),{status:502});
  }
  await assert.rejects(analyze(request,{...deps,generate:async()=>({})}),{status:422});
});
