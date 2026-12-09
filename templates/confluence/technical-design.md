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

## Impact on existing configuration

| Existing component | What it does today | Effect of this design | How it stays working |
| --- | --- | --- | --- |

Every item on the existing-customizations list appears here, even when the effect is "none".

## Test plan

| Story | Acceptance criterion | How it is tested (Apex test, Jest, data check, needs a person) |
| --- | --- | --- |

## Deployment notes

<Order of deployment, manual steps, settings that cannot be deployed.>

## Open questions

- <question, owner>
