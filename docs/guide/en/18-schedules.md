# Automations

Send an instruction to a conversation automatically on a schedule — once, daily, or on a recurring rule. Automations run on the host and follow the host's time zone.

<!-- nav: catalogAllFeatures,catalogSchedules -->
`All features › Automations` · [Open](dshgo://open/schedules)

Filter the list by **Active** or **Ended**, or search by name, instruction or rule. Each row shows its rule and next run (or last run once ended).

## Creating and editing

Tap **New** and enter the name, instruction and schedule. A new task starts in its own chat by default. Choose an existing chat to keep scheduled instructions and ordinary messages in the same history.

Open a task to inspect its rule, instruction and run history, edit it, run it now or delete it. Tap a history row with an arrow to open the chat that received that run. If the destination is unknown or unavailable, the record remains readable. Ended tasks cannot be edited.

## Authorization

Creating or editing a schedule saves directly, with no separate authorization; subagents are accepted directly too.

## Notes

- A due task runs in the conversation that created it; if that conversation is deleted or the host no longer supports it, it will not run.
- Times follow the host's time zone; tasks remain on the host where they were created.
