/* core/lib/lib_num.h: numbers from text, the way Godot's String reads
   them, so the port matches the old GDScript. See lib/CONTRACT.md */
#ifndef LIB_NUM_H
# define LIB_NUM_H
# include <stdbool.h>
# include <stddef.h>
# include <stdint.h>

bool	lib_num_is_float(const char *s, size_t len);
bool	lib_num_parse_float(const char *s, size_t len, double *out);
int64_t	lib_num_to_int(const char *s, size_t len);

#endif
