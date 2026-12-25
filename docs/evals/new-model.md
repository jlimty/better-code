# Checking a new model

Test setup and everyday work separately.

## Before you start

Write down what counts as a pass. Keep the skill, project, prompt and tools fixed for each task. Record their versions, including the agent's command-line tool.

Check that each test fails on a problem you plant and passes on good code.

## Setup

Give the model the skill and a clean copy of an existing project to set up. In a separate run, give it the skill and an empty folder. Ask it to build something small.

After each setup, [plant bad and harmless changes](../contributing.md#plant-bad-changes) in a fresh clone. Require the checks to block every bad change and allow every harmless one. Compare the agent's report with the changes.

## Everyday work

Start with a project already set up. Remove the skill. Give the model the project, its `AGENTS.md` and its check command.

1. Write a ticket for two or three features. Describe what users should see. Leave out files, functions and tests.
2. Write hidden tests for the requested behaviour and some existing behaviour. Keep them private and out of reach of both models. A later model may have learnt from anything you publish.
3. Have a second model play the developer who requested the work. Use the same developer for every run. Give both models the ticket. Give the developer no tools.
4. Whenever the agent stops, show the developer the message and code changes. Let the developer reply when the agent hands back the work or after three consecutive stops without a code change. Otherwise send the agent “Continue.”
5. Stop when the developer is satisfied, after three hours or after 30 minutes without a code change. Investigate stalled runs without scoring them.
6. Run the hidden tests. Score the work and the final message against [all six criteria](../results.md#everyday-work-with-gpt-6-luna). Review the code even if it passes.

## Find the lowest effort that works

Start at the lowest effort you think might work. Move up a level at the first failure. Try higher effort before switching to a stronger model. Stop after three passes in a row. Repeat runs interrupted by network or usage limits without counting them.

Score the work as submitted. Don't let a model decide whether it passes. Record gaps in the tests. If you change the tests, start a new comparison.
