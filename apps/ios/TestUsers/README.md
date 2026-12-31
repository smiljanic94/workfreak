# Made-up users

One JSON file per user. To add one, copy the closest file, change it and run `python3 apps/ios/testlab.py open <file name>`. Nothing else needs to know about it. Use made-up numbers, never your own health data.

Only `name` and `about` are required.

- `language`: `sr`, `en`, `de`, `es` or `fr`
- `onboarded`: `false` starts at first setup. Leave out the rest then.
- `profile`: `weight`, `target`, `weeks` and `height`, plus optional `sex` (`m` or `z`), `age`, `lifting` (`new`, `some`, `regular`), `startWeight`, `started`, `weighed` and `maintain`. `started` and `weighed` are days ago. With `maintain` set to `true` the user keeps `target` instead of losing weight.
- `wake`, `trains`: a wake-up time such as `07:00`, and `beforeWork`, `afterWork`, `morning` or `evening`. Leave them out for someone who hasn't said.
- `meals`: `days`, `time`, `name`, `kcal`, `protein`, and optional `carbs` and `fat`
- `training`: `days`, `type`, and `lifts` by exercise key, each with `kg`, `reps`, `sets` and an optional weekly `gain`. The keys are in `Common/TrainingPlan.swift`. An exercise must belong to that workout type at normal energy.
- `ownWorkouts`: `name` and `list` of exercise keys
- `habits`: `kind`, and optional `title`, `limit`, `bed`, `started`, `yes` and `no`. The kinds are in `HabitStore.swift`. At most three.
- `health`: `steps`, `weight`, `sleep`, `workouts`, `restingPulse` and `hrv` (milliseconds), written to the simulator's Apple Health
- `calendar`: today's meetings, each with `title`, `from` and `to`
- `reminders`, `assistant`: `true` turns them on

`days` counts back from today: `0` is today, `1-30` the last thirty days without today, `1-30/2` every other one, and `2,5,9` just those. Anything later than the current time is left out.
