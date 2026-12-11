# <Epic name>: how it works

*For the people who use and support the solution. Plain words, no API names unless a reader needs one.*

> Template note, not part of the page: write the page in HTML (`contentFormat: html`, following `getContentFormatGuide`), under the run's parent page. The diagram is Mermaid source rendered by `sf-adsd diagram`, shown as:
>
> ```html
> <img src="<image URL>" alt="<what it shows>">
> <details><summary>Diagram source</summary><pre><code class="language-mermaid"><the source, HTML-escaped></code></pre></details>
> ```
>
> Skip the diagram when it adds nothing (a single step); when it would not render, show its source in a code block without an image and say so.

## What it is for

<The business problem and what changes for the users, in 3 to 5 sentences.>

## Who uses it

| Role | What they do with it |
| --- | --- |
| <role> | <in one line> |

## The process, step by step

1. <step: who does what, what the system does>
2. ...

### Process diagram

<One Mermaid `flowchart` of the process from the user's point of view: who does what, and what the system does in answer, in the order a user meets it. Role and step names only, no record data. Skip it when it adds nothing.>

## What each role needs to know

### <role>

- <what is new for them, where to find it, what to do when something looks wrong>

## Settings an administrator can change

| Setting | Where | What it does |
| --- | --- | --- |

## Limits and known gaps

- <what the solution does not do yet, including stories dropped from the run>

## Related

- Jira epic: <link>
- Technical design: <link>
