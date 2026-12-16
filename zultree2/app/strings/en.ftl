### zultree2's words (the desktop app): the build makes strings.ctx of this file and its
### translations (l10n/build/generate.ctx says how).

# The main window's title: the program's name.
window-title = zultree2

## The menus.
menu-file = File
menu-view = View
menu-quit = Quit

## The panels' tabs.
tab-units = Units

## Units: the repos and their units.
units-filter = Filter units
# The two groups: repos with activity in the last 7 days, and every repo.
units-recent = Recent
units-all = All
# Recent with no repo active in the last 7 days.
units-recent-none = Nothing in the last 7 days
units-no-repos = No repos yet
# A repo with no unit, and one whose units are all done (and hidden).
units-no-units = No units yet
units-all-done = Every unit is done
units-no-match = No unit matches
# The toggle at the panel's foot: done units shown too.
units-show-done = Show done
units-show-done-tooltip = Show the units that are done
# A repo's count of open units, in its row's tooltip.
# @arg count: i64
units-open-count = { $count ->
    [one] one open unit
   *[other] { $count } open units
}
# A parent's children done of all of them, in its row ("2/4").
# @arg done: i64
# @arg count: i64
unit-children-done = { $done }/{ $count }
# A unit's title shown when it has none.
unit-untitled = Untitled

## The unit group with no tab.
group-no-unit = No unit open
group-no-unit-hint = Pick a unit in Units

## A unit's tab.
unit-done = Done
unit-open = Open
unit-description = Description
unit-no-description = No description
# The unit is no longer in the store.
unit-gone = This unit was deleted
