# @source 28dd5be7
files = { $count ->
    [one] eine Datei
   *[other] { $count } Dateien
}

# @source 24c08cf2
greeting = Hallo, { $name }

# @source e8a07ab5
title = { -app }-Einstellungen
    .tooltip = Ändern, wie { -app } arbeitet

-app = Aufgaben
