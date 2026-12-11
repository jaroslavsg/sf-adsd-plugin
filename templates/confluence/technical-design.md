# <EPIC-KEY> <epic name>: technical design

*For developers, reviewers and administrators. Each section names the stories it serves.*

Status: <draft for approval | approved | as built> · Jira epic: <link> · Technical stories: <data model and access key>, <pages and layouts key>

> Template note, not part of the page: write the page in HTML (`contentFormat: html`, following `getContentFormatGuide`), under the run's parent page. Each diagram is Mermaid source rendered by `sf-adsd diagram`, shown as:
>
> ```html
> <img src="<image URL>" alt="<what it shows>">
> <details><summary>Diagram source</summary><pre><code class="language-mermaid"><the source, HTML-escaped></code></pre></details>
> ```
>
> Skip a diagram when it adds nothing (one object, a single step); when it would not render, show its source in a code block without an image and say so.

## Overview

<The solution in 5 to 8 sentences.>

### Component diagram

<When more than two parts work together: a Mermaid `flowchart` of the components (objects, Flows, classes, LWCs, pages, outside systems) and how they call or feed each other. Skip it when it adds nothing.>

## Decisions

| # | Decision | Options considered | Choice and reason | Stories |
| --- | --- | --- | --- | --- |
| 1 | <e.g. where the rule lives> | <configuration / Flow / Apex> | <choice, and why it fits the guideline and the org> | <keys> |

Every choice between configuration and code is in this table, with its reason.

## Data model

<An ERD of the new and changed objects and their relationships (Mermaid `erDiagram`, existing objects shown only where a new relationship meets them). Skip it when it adds nothing.>

| Object | Field | Type | Purpose | Stories |
| --- | --- | --- | --- | --- |

## Automation

| Component | Type | Trigger or entry point | What it does | Stories |
| --- | --- | --- | --- | --- |

### Process flow: <process name>

<One per automated process (Flow, trigger, scheduled job): a Mermaid `flowchart` from the triggering event through each decision to the result. Skip it when it adds nothing.>

## User interface

| Component | Where it appears | What it shows or does | Stories |
| --- | --- | --- | --- |

## Security and access

<Permission sets, field access, sharing, and who gets what.>

The data model and access story, built first, creates the permission sets with object and field access and assigns them to the run's Salesforce CLI user. That way every later story is checked with real records from the start. The pages and layouts story, built last, adds the access to what the user stories create (Apex classes, custom permissions, Flows, tabs, the app). User stories do not edit permission sets; every permission-set file a story edits is in its `components`.

## Technical stories

| Story | What it holds | Built |
| --- | --- | --- |
| <key> Technical: data model and access | every new or changed object, field and record type; the permission sets, with object and field access only, and their assignment to the run user | first |
| <key> Technical: pages and layouts | record pages, page layouts, compact layouts, list views, tabs, the app, placing the new components on pages; the access to the components the user stories create (Apex class access, custom permissions, Flow access, tab and app visibility), added to the permission sets | last, depending on every user story |

<A technical story skipped because it would be empty (the pages story only when it has no page changes and no component access to give), and a page or layout component kept in a user story because only that story touches it: which and why.>

## Build order

| Step | key | layers | main object | components | depends on | design sections |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | <data model and access key> | config | <object> | <the metadata files it creates or changes> | - | <sections> |
| 2 | <user story key> | <config, apex, lwc> | <object> | <its own files> | <data model key> | <sections> |
| n | <pages and layouts key> | config | <object> | <pages, layouts, tabs, app, permission sets> | <every user story> | <sections> |

`components` are the metadata files a story creates or changes; `depends on` names the earlier stories whose work it needs, or whose files it also edits (`-` when none). Two stories with no `depends on` link between them never list the same file. Each link stacks the story's branch on the other's: the branch plan follows from this column.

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
