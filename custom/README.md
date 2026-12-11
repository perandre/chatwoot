# custom/ — fork overlay

Fork-specific code lives here so merges from upstream Chatwoot stay conflict-free. Core has two small hooks:

- `config/application.rb` autoloads `custom/app/**`. Modules under `custom/app/**/custom/` extend core classes that call `prepend_mod_with` (same mechanism as `enterprise/`).
- `config/application.rb` also puts `custom/app/views` first on the view path (a view there replaces the core view with the same path) and loads `custom/config/locales/*.yml` for server-rendered strings.
- `vite.config.ts` loads `custom/vite-overrides.ts`: a file at `custom/javascript/<path>` replaces `app/javascript/<path>`. To extend instead of copy, the override imports `<same path>?original`.
- `tailwind.config.js` scans `custom/javascript/**/*.vue` and `custom/app/views/**/*.erb` for classes.
- `app/javascript/entrypoints/dashboard.js` imports `custom/theme/tindre.css`, and `tailwind.config.js` merges `custom/theme/colors.js` into the `n-*` palette.
- `config/routes.rb` draws `custom/config/routes/custom.rb` (`config/application.rb` adds that folder to the route paths).

After an upstream merge, check each overridden file against its original for changed props or APIs.

## Tindre look for the dashboard

- `theme/tindre.css`: remaps Chatwoot's colour variables to tindre.app's tokens (warm neutrals in `--slate-*`, the blue accent and `--brand` to Tindre's olive in light mode and pale yellow in dark mode, agent bubbles to Tindre's own-message surface), switches the font to Mona Sans (Google Fonts) and draws the content area as an inset rounded panel. Dashboard only; the widget, portal and login pages keep Chatwoot's look.
- `theme/colors.js`: makes `n-brand` read `--brand`, falling back to Chatwoot's blue where the theme file is not loaded.
- After an upstream merge, check `_next-colors.scss` for new or renamed variables, and that `main.bg-n-surface-1` / `aside.bg-n-background` still match the dashboard shell (`Dashboard.vue`, `Sidebar.vue`).

## Tindre in the reply editor (POC)

- `javascript/dashboard/components/widgets/WootWriter/CopilotMenuBar.vue`: the AI menu shows only "Suggest a reply" and "Summarize the conversation".
- `app/controllers/custom/api/v1/accounts/captain/tasks_controller.rb`: those actions (and follow-ups) ask Tindre instead of Captain's LLM.
- `javascript/dashboard/components/widgets/WootWriter/ReplyTopPanel.vue`: the AI menu button shows the Tindre mark (`i-woot-tindre`, defined in `theme/icons.js` and merged in `tailwind.config.js`).
- `javascript/dashboard/components/widgets/conversation/ReplyBoxBanner.vue`: the "handled by the bot" banner on pending conversations shows the Tindre mark.
- `javascript/dashboard/components/widgets/conversation/copilot/CaptainLoader.vue`: the "thinking" animation bounces the Tindre mark.
- `javascript/dashboard/i18n/index.js`: extends core's messages (via `?original`) so the reply editor's AI texts say Tindre instead of Copilot (en, no).
- `app/services/tindre/assist_service.rb`: the reply editor's actions, label and priority suggestions and automation conditions, asked through `Tindre::Client`.

## Tindre classifies conversations

Behind the `captain_classifier` feature flag (off by default, not a premium feature; the dashboard shows the suggest buttons and the automation "Captain condition" once it is on):

- `app/services/custom/captain/automation_condition_service.rb`: automation rules' Captain conditions are judged by Tindre, all conditions of a rule in one call. Core still decides when to ask, and any Tindre error counts as "condition not met".
- `app/controllers/custom/api/v1/accounts/conversations/suggestions_controller.rb`: the label and priority suggest buttons ask Tindre. Tindre gives no score, so `probability` and `confidence` are `null`; the dashboard does not show them.

Enable for an account: `bundle exec rails runner "Account.find(<id>).enable_features!('captain_classifier')"` (or Super Admin → Accounts → features).

## Tindre answers help-centre searches

- `app/controllers/custom/public/api/v1/portals/search_controller.rb`: `/hc/:slug/:locale/search.json?query=` returns Tindre's answer as `{ answer, answer_html, no_answer, sources }`; only http(s) sources are passed on. The HTML search page is unchanged.
- `app/views/public/api/v1/portals/search/_search_handler.html.erb`: copy of core's partial plus a box above the article results that fetches that JSON after the page has loaded and hides itself if Tindre has no answer or fails. After an upstream merge, compare its first `<script>` with the core partial.
- `config/locales/en.yml`, `no.yml`: the box's texts.

Every search page load costs one Tindre call; the only rate limit is Rack::Attack's general `req/ip` throttle (`RACK_ATTACK_LIMIT`, default 3000/min per IP).

## Tindre as the inbox bot

Tindre is the inbox's agent bot, run inside Chatwoot (no webhook). An agent bot counts as Tindre when its `bot_config` has a `tindre` section and it has no `outgoing_url`:

```ruby
AgentBot.find(<id>).update!(outgoing_url: nil, bot_config: { 'tindre' => {
  'teams' => { 'faktura' => 2, 'abonnement' => 1, 'nummerflytt' => 1, 'esim' => 3, 'teknisk' => 3 }, # email category -> team id
  'auto_reply_categories' => ['esim'] # categories Tindre answers itself; the rest get a draft note
} })
```

Connect it to the chat and email inboxes (Settings → Inboxes → Bot configuration), so their new conversations start as pending.

- `app/dispatchers/custom/async_dispatcher.rb` adds `listeners/tindre_listener.rb`, which hands events in Tindre inboxes to `jobs/tindre/event_job.rb` (not retried, so a customer never gets two answers).
- `services/tindre/chat_service.rb`: answers chat customers while the conversation is pending; hands over (note, `overlevering` label, priority, open) when the customer asks for a human or Tindre has nothing in its knowledge; says so when an agent takes over or hands the chat back with "Mark as pending".
- `services/tindre/email_triage_service.rb`: sorts a new email (category, priority, team, labels) and writes a draft note, or answers it itself for `auto_reply_categories`. Chatwoot sends the answer through the inbox's SMTP.
- `services/tindre/resolved_review_service.rb`: when a human answered, a resolved conversation gets a standards check (note, `avvik` label) and the answer is offered to Tindre's review Area as a Q&A.
- `services/tindre/client.rb`: the Tindre API. Thread ids and session tokens are kept in Redis for 7 days.
- `services/tindre/trace.rb`, `controllers/tindre/panel_controller.rb`, `views/tindre/panel/show.html.erb`: what Tindre did per conversation (Redis, newest 50, 30 days), shown by the Dashboard App `https://<host>/tindre/panel?key=<TINDRE_PANEL_KEY>`.
- `config/locales/*.yml` (`tindre.*`): what Tindre tells customers, in the account's language.

Env: `TINDRE_AGENT_ID`, `TINDRE_AGENT_TOKEN` (the agent's secret key, `tnd_agk_…`), `TINDRE_PAT` and `TINDRE_REVIEW_AREA_ID` (learning), `TINDRE_PANEL_KEY`.
