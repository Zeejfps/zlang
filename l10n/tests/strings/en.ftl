### l10n's tests: the English every accessor test reads.

# A count of files.
files = { $count ->
    [one] one file
   *[other] { $count } files
}

# @arg size: f64
size = { NUMBER($size, maximumFractionDigits: 1) } MB

place = You came { NUMBER($pos, type: "ordinal") ->
    [one] { $pos }st
    [two] { $pos }nd
    [few] { $pos }rd
   *[other] { $pos }th
}

greeting = Hello, { $name }

title = { -app } settings
    .tooltip = Change how { -app } works

-app = Tasks

only-english = Only in English

exact = { $n ->
    [0] nothing
    [one] one thing
   *[other] { $n } things
}

kind = { $kind ->
    [file] A file
   *[other] Something
}

# A select on text whose keys happen to be plural categories' names.
# @arg mode: []u8
mode = { $mode ->
    [one] Single
   *[other] Multiple
}

amount = { 12345.5 } units

# Accessors named as the accessors' own fields.
lang = Language
args = Arguments
put = Put

# The test language pads by the variant that is written.
length = { $size ->
    [long] a long variant, many times the length of the other
   *[short] S
}
