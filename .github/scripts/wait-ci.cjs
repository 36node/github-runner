const assert = require('node:assert/strict');

function selectRun(runs, sha) {
  return runs.filter(r => r.head_sha === sha && r.event === 'push' && r.head_branch === 'main')
    .sort((a, b) => b.id - a.id)[0];
}

async function waitForCI({ github, context, core, sha, sleep = ms => new Promise(r => setTimeout(r, ms)) }) {
  assert.match(sha, /^[a-f0-9]{40}$/);
  for (let i = 0; i < 120; i++) {
    const { data } = await github.rest.actions.listWorkflowRuns({
      ...context.repo, workflow_id: 'ci.yml', head_sha: sha, event: 'push', per_page: 100,
    });
    const run = selectRun(data.workflow_runs, sha);
    if (run?.status === 'completed') {
      assert.equal(run.conclusion, 'success', `CI ${run.id} did not succeed: ${run.conclusion}`);
      core.setOutput('run_id', String(run.id));
      core.setOutput('attempt', String(run.run_attempt));
      return;
    }
    await sleep(10000);
  }
  throw new Error(`Timed out waiting for main CI at ${sha}`);
}
module.exports = { selectRun, waitForCI };
