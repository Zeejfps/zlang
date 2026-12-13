// Writes each of its arguments in brackets on a line of its own, in UTF-8.
for (const a of process.argv.slice(2)) process.stdout.write("[" + a + "]\n");
