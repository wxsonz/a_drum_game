# stubs/: stand-ins while the core is being built

One file per core folder: empty update functions and read functions that
return 0. The Makefile puts `stubs/<x>_stub.c` into `libcore.a` only while
`core/<x>/` has no `.c` file of its own, so the tools link and run before
every system exists (START-4 builds tools before systems). Part of the top;
delete this folder once every system has code.
