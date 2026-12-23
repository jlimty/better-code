# Checking a new model

Models change often. When a new one comes out, we keep the skill's wording and test two tasks separately.

1. **Setup.** Can the model use the skill to set up a project whose check blocks bad changes and allows good ones?
2. **Everyday work.** Can the model build features in a project the skill set up? How much effort does it need?

A model that can't set up a project may still do everyday work well. See [Results by agent](../results.md) for our findings so far.

## Before the first run

- **Decide what counts as a pass.** Write it down. Don't change it after you've seen a result.
- **Test your checks.** Plant a problem for each check and watch it fail. Then run the checks on known good code and watch them pass. You can't tell whether a check works until you've seen it fail.
- **Change only the model.** Keep the skill, project, prompt and tools the same. Record their versions with each result. Include the version of the agent's command-line tool.
- **Keep your tests private.** A later model may have learnt from anything you publish. Our hidden tests aren't in this repository for that reason.

## Check the setup

Give the model the skill and a clean copy of an existing project. Then give it the skill and an empty folder. Ask it to build something small. The model may miss rules in a new project that it followed in an existing one.

When the agent finishes, [plant bad changes](../contributing.md#plant-bad-changes) in a fresh clone. To pass, the project's check must do both of the following.

- Block every bad change and name the file, test or package.
- Allow every harmless change.

Harmless changes matter just as much. People turn off checks that block good work.

Review the agent's other changes. Compare its report with what you saw.

## Check everyday work

Start from a finished setup. Another model may have made it. Remove the skill, then give the model the project, its `AGENTS.md` and its check command.

**Write a ticket.** Ask for two or three features as a product owner would. Describe what each does and what people should see. Leave out files, functions and tests.

**Write hidden tests.** Cover each feature and some existing behaviour. Test only what the ticket specifies. Keep the tests where the model can't read them. Run them after the agent finishes.

**Use a second model to play the developer** who asked for the work. Use the same one every time. Give it the ticket and no tools. Keep the hidden tests from it. It never runs the project's check.

After each stop, show the developer the agent's message and the diff. The developer replies when the agent hands back the work or after three stops in a row without a code change. At any other stop, send the agent “Continue.”

**End the run** when the developer is satisfied, after three hours or after 30 minutes without a code change. If a run stalls, find out why. Don't score it.

A run passes if it meets all [six criteria](../results.md#luna-in-a-project-the-current-skill-set-up).

## Find the lowest level that works

Start with the lowest effort that might work. At the first failure, move up a level. Increase effort first, then try a stronger model. Stop after three passes in a row. If a network problem or usage limit ends a run, repeat it without counting it.

Don't reword the skill to help a weaker model. We set up 18 TypeScript projects with different wordings. The check blocked all 13 bad changes every time. A few edits helped. We moved a rule to the section every project uses. We also asked for proof of a specific case.

## Read the results

- **Judge the final code.** Don't score what the agent says or how it got there. Don't let a model decide whether a run passes.
- **Report the runs you recorded.** Don't fix the agent's code to see what might have happened.
- **Treat one or two runs with caution.** One run can easily miss a mistake that happens once in five runs. Two runs can't tell you whether new wording works better.
- **Review the code from a passing run.** Hidden tests miss things too. Ours missed a wrong travel date.
- **Record gaps in your tests.** Leave them until you're ready for a new baseline. Once you change the tests, you can't compare new results with old ones.

## Allow enough time

Setup took 4 to 10 minutes. Planting runs the project's check once for each change. We planted about 30 changes, which took 1 to 10 minutes in projects whose check takes 2 to 17 seconds. Everyday work took 11 to 16 minutes per run with the model we recommend. If someone is using the computer, run one evaluation at a time.
