# <Epic name>: technical design

*For developers, reviewers and administrators. Each section names the stories it serves.*

Status: <draft for approval | approved | as built> · Jira epic: <link>

## Overview

<The solution in 5 to 8 sentences, and a component diagram if more than three parts work together.>

## Decisions

| # | Decision | Options considered | Choice and reason | Stories |
| --- | --- | --- | --- | --- |
| 1 | <e.g. where the rule lives> | <configuration / Flow / Apex> | <choice, and why it fits the guideline and the org> | <keys> |

Every choice between configuration and code is in this table, with its reason.

## Data model

| Object | Field | Type | Purpose | Stories |
| --- | --- | --- | --- | --- |

## Automation

| Component | Type | Trigger or entry point | What it does | Stories |
| --- | --- | --- | --- | --- |

## User interface

| Component | Where it appears | What it shows or does | Stories |
| --- | --- | --- | --- |

## Security and access

<Permission sets, field access, sharing, and who gets what.>

The permission sets are created, and assigned to the run's Salesforce CLI user, in build step 1 (the first story that creates an object or field); each later story adds its own fields to them. That way every story is checked with real records from the start. <If access cannot come first, the step where it comes and why.>

## Build order

| Step | Story | Layers (config, apex, lwc) | Main object | What it builds |
| --- | --- | --- | --- | --- |
| 1 | <key> | <layers> | <object> | <including the permission sets and their assignment to the run user> |

## Impact on existing configuration

| Existing component | What it does today | Effect of this design | How it stays working |
| --- | --- | --- | --- |

Every item on the existing-customizations list appears here, even when the effect is "none".

## Test plan

| Story | Acceptance criterion | How it is tested (Apex test, Jest, data check, needs a person) |
| --- | --- | --- |

## Deployment notes

<Order of deployment, manual steps, settings that cannot be deployed.>

Release test level: <RunLocalTests | RunSpecifiedTests with the run's own test classes, because these tests that existed before the run fail: ...>. <A level other than RunLocalTests is a decision for gate 2.>

## Open questions

- <question, owner>
