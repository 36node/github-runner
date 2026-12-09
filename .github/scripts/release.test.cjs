const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const { selectRun, waitForCI } = require('./wait-ci.cjs');
const sha = 'a'.repeat(40);
const run = {id: 12, head_sha: sha, event: 'push', head_branch: 'main', status: 'completed', conclusion: 'success', run_attempt: 2};
test('only exact main push is eligible; newest run wins', () => {
  assert.equal(selectRun([run, {...run,id:13,event:'pull_request'}, {...run,id:14,head_sha:'b'.repeat(40)}],sha).id,12);
  assert.equal(selectRun([run,{...run,id:15}],sha).id,15);
});
test('waits for CI success and preserves attempt', async () => {
  let calls=0; const outputs={};
  await waitForCI({github:{rest:{actions:{listWorkflowRuns:async()=>({data:{workflow_runs:++calls===1?[]:[run]}})}}},context:{repo:{}},core:{setOutput:(k,v)=>outputs[k]=v},sha,sleep:async()=>{}});
  assert.deepEqual(outputs,{run_id:'12',attempt:'2'});
});
for (const conclusion of ['failure','cancelled','skipped']) test(`rejects ${conclusion} CI`,async()=>{
  await assert.rejects(waitForCI({github:{rest:{actions:{listWorkflowRuns:async()=>({data:{workflow_runs:[{...run,conclusion}]}})}}},context:{repo:{}},core:{},sha}));
});
function promote(mode, recordSha=sha, profile='default') {
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'runner-release-'));
  try {
    fs.writeFileSync(path.join(dir,'docker'),`#!/bin/sh
printf '%s\\n' "$*" >> "$CALLS"
case "$*" in
  *'imagetools inspect'*'@sha256:'*) echo "$DIGEST" ;;
  *'imagetools inspect'*'v1.7.0'*)
    if [ -f "$CREATED" ]; then echo "$DIGEST";
    elif [ "$MODE" = conflict ]; then echo "sha256:other";
    elif [ "$MODE" = auth ]; then echo 'unauthorized' >&2; exit 1;
    else echo 'manifest unknown' >&2; exit 1; fi ;;
  *'imagetools create'*) touch "$CREATED" ;;
  *) exit 99 ;;
esac
`,{mode:0o755});
    const record=path.join(dir,'record.json');
    fs.writeFileSync(record,JSON.stringify({sha:recordSha,run:'12',attempt:'2',profile,digest:'sha256:'+'c'.repeat(64)}));
    const result=spawnSync('bash',[path.join(__dirname,'promote-image.sh')],{encoding:'utf8',env:{...process.env,PATH:dir+':'+process.env.PATH,DOCKER_IMAGE:'registry/runner',RELEASE_TAG:'v1.7.0',RELEASE_SHA:sha,CI_RUN_ID:'12',CI_ATTEMPT:'2',PROFILE:profile,RECORD_PATH:record,GITHUB_STEP_SUMMARY:path.join(dir,'summary'),PUBLISH_LATEST:'false',CALLS:path.join(dir,'calls'),CREATED:path.join(dir,'created'),MODE:mode,DIGEST:'sha256:'+'c'.repeat(64)}});
    return {status:result.status, calls:fs.existsSync(path.join(dir,'calls'))?fs.readFileSync(path.join(dir,'calls'),'utf8'):''};
  } finally { fs.rmSync(dir,{recursive:true,force:true}); }
}
for(const profile of ['default','mekong']) test(`promotes ${profile} by exact digest without building`,()=>{
  const r=promote('missing',sha,profile);assert.equal(r.status,0);assert.match(r.calls,/imagetools create --prefer-index=false/);assert.doesNotMatch(r.calls,/buildx build/);assert.match(r.calls,new RegExp('v1.7.0'+(profile==='mekong'?'-mekong':'')));
});
for(const mode of ['conflict','auth']) test(`fails closed on ${mode}`,()=>{const r=promote(mode);assert.notEqual(r.status,0);assert.doesNotMatch(r.calls,/imagetools create/);});
test('rejects record from another commit before registry mutation',()=>{const r=promote('missing','b'.repeat(40));assert.notEqual(r.status,0);assert.equal(r.calls,'');});
