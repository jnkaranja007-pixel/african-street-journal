// Prints the OpenRouter key's tier and limits (never the key itself). Not a model call.
const res = await fetch('https://openrouter.ai/api/v1/key', { headers: { Authorization: 'Bearer ' + process.env.OPENROUTER_API_KEY } });
const body = await res.json().catch(() => ({}));
const d = body.data || {};
console.log('status ' + res.status + ': is_free_tier=' + d.is_free_tier + ' limit=' + d.limit + ' limit_remaining=' + d.limit_remaining +
  ' usage_daily=' + d.usage_daily + ' rate_limit=' + JSON.stringify(d.rate_limit || null));
