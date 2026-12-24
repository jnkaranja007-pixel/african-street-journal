# Ask the desk: the answering Worker

The front page's **Ask the desk** button already finds and lists the stories that match a
question, from today's edition and the last 30 days. This Worker adds a short written answer
on top of that list. An AI model writes the answer from those stories only, and every
sentence cites one of them.

How it stays honest:

- The page picks the stories, and the model only sees those.
- The Worker drops any sentence with a figure that is not in the stories, or a citation
  that points to no story.
- It asks Claude Haiku 5.5 first (`SMART_MODEL`, about $0.0006 an answer), then the free
  models, then one low-cost backup (`PAID_MODEL`). The key's own $1 credit limit is the most
  it can ever spend; once that is gone, only the free models answer.
- Questions are not stored. They do pass through OpenRouter and the model's provider,
  and free providers may keep prompts. The panel asks readers to leave out personal details.
- Each reader gets 6 questions a minute and 60 a day. This is a best effort, because
  Cloudflare may restart the Worker. OpenRouter's daily limit on free requests sets the
  hard ceiling.

If the Worker is down, busy or not configured, the panel shows the story list as before.

Deployed 1 Dec 2026 as `asj-ask`; since 10 Dec 2026 the site calls it at https://ask.africanstreetjournal.com/ask (a Custom Domain on the Worker, so the page no longer shows the account name in a workers.dev address). It was pasted into the dashboard
from this file, so after a change here, paste it again (Edit code > Deploy).

## Deploy (about ten minutes, no Node needed)

1. **Make a key of its own.** On openrouter.ai, go to Settings > Keys > Create key. Name it
   `asj-ask` and give it a credit limit of $1. That limit is the hard cap on what answers
   can cost. Copy the key.
2. **Create the Worker.** In the Cloudflare dashboard, go to Workers & Pages > Create >
   Create Worker. Name it `asj-ask` and click Deploy.
3. **Add the code.** Click Edit code, replace everything with the contents of `worker.js`,
   then click Deploy.
4. **Add the key.** Go to the Worker's Settings > Variables and Secrets > Add. Choose type
   Secret, name `OPENROUTER_API_KEY`, and paste the key from step 1. Click Deploy.
5. **Check it.** Open `https://asj-ask.<your-subdomain>.workers.dev/ask` in a browser. You
   should see `{"error":"method"}`, which means it is running and only takes questions from
   the site.
6. **Send the address to Claude** (it is not a secret), or set it yourself in `index.html`:
   `<meta name="asj-ask-endpoint" content="https://asj-ask.<your-subdomain>.workers.dev/ask">`.

## Optional settings (Settings > Variables, plain text)

- `ASK_MODELS`: comma-separated `:free` model ids to try in order. If it is unset, the
  Worker uses the list at the top of `worker.js`. Free models come and go; if answers stop,
  check openrouter.ai/models?q=free.
- `ASK_SMART_MODEL`, `ASK_PAID_MODEL`: the first model and the last-resort one, or `off` for
  either. With both `off` it uses free models only.
- `ASK_ORIGINS`: extra sites allowed to call the Worker. Localhost is always allowed, for
  testing.

## Testing before or after a change

Go to Actions > **Ask the desk test** > Run workflow. It runs `worker.js` against the real
models with today's edition, using the desk's `OPENROUTER_API_KEY`, and prints six
questions with their answers. These include a Swahili question, a prediction it should
decline, and a prompt-injection attempt.

To point one browser at a test Worker, run this in the browser console:
`localStorage.setItem('asj-ask-endpoint', 'https://...workers.dev/ask')`.
To stop, run `localStorage.removeItem('asj-ask-endpoint')`.

## Undo

Empty the `asj-ask-endpoint` meta tag. The panel goes back to lists only. Then delete the
Worker and the key.
