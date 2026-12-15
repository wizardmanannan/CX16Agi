function fail(message) {
    print "release bundle: " message > "/dev/stderr"
    failed = 1
    exit 2
}

function field(line, key, value) {
    if (!match(line, key "[ \t]*=[ \t]*")) return ""
    value = substr(line, RSTART + RLENGTH)
    sub(/,.*/, "", value)
    gsub(/^[ \t]+|[ \t]+$|"/, "", value)
    return value
}

function hex(value, i, digit, result) {
    for (i = 1; i <= length(value); ++i) {
        digit = index("0123456789ABCDEF", toupper(substr(value, i, 1))) - 1
        if (digit < 0) fail("invalid map address or size " value)
        result = result * 16 + digit
    }
    return result + 0
}

function require_image(segment, image) {
    if (!(segment in sizes) || files[loads[segment]] != image)
        fail("missing mapping or map row for " segment " in " image)
}

# Read the linker configuration before its segment map.
FNR == NR {
    line = $0
    sub(/#.*/, "", line)
    if (line ~ /^[ \t]*MEMORY[ \t]*[{]/) section = "MEMORY"
    if (line ~ /^[ \t]*SEGMENTS[ \t]*[{]/) section = "SEGMENTS"
    if (line ~ /^[ \t]*[}]/) section = ""
    if (section && match(line, /^[ \t]*[A-Za-z_][A-Za-z_0-9]*:/)) {
        name = substr(line, RSTART, RLENGTH)
        gsub(/^[ \t]+|:$/, "", name)
        if (section == "MEMORY") files[name] = field(line, "file")
        else loads[name] = field(line, "load")
    }
    next
}

/^Segment list:/ { in_segments = 1; next }
/^Exports list/ { in_segments = 0; next }
in_segments && NF >= 5 && $2 ~ /^[0-9A-Fa-f]+$/ && $3 ~ /^[0-9A-Fa-f]+$/ && $4 ~ /^[0-9A-Fa-f]+$/ {
    sizes[$1] = hex($4)
    if (files[loads[$1]] == "%O" && sizes[$1]) {
        start = hex($2)
        end = hex($3)
        if (!have_program || start < first) first = start
        if (!have_program || end > last) last = end
        have_program = 1
    }
}

END {
    if (failed) exit 2
    if (!have_program || last < first) fail("missing program image in linker map")
    require_image("RAMINIT", "%O.INIT")
    if (sizes["RAMINITADDR"]) fail(".INIT must be headerless")

    print "CX16-AGI-BUNDLE 1"
    print "agi.cx16 " last - first + 1
    print "agi.cx16.INIT " sizes["RAMINIT"]
    count = split(banks, bank, " ")
    for (i = 1; i <= count; ++i) {
        segment = "BANKRAM" bank[i]
        address = "BRAM" bank[i] "ADDR"
        image = "%O." bank[i]
        require_image(segment, image)
        if (bank[i] ~ /^0[1-9]$/) {
            require_image(address, image)
            if (sizes[address] != 2) fail("missing two-byte load address for bank " bank[i])
        } else if (sizes[address]) fail("unexpected load address for bank " bank[i])
        print "agi.cx16." bank[i] " " sizes[segment] + sizes[address]
    }
    if ("BANKRAM3F" in loads) {
        require_image("BANKRAM3F", "%O.3F")
        print "agi.cx16.3F " sizes["BANKRAM3F"]
    }
    if ("SCENE0" in loads) {
        for (i = 0; i < 4; ++i) {
            require_image("SCENE" i, "%O.L" i)
            print "agi.cx16.L" i " " sizes["SCENE" i]
        }
    }
}
