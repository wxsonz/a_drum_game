/* tools/pin_diff.c: compares two dumps line by line (B7). Stands on its own:
   the Makefile links it without libcore. */
#include <math.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

# define DIFF_LINE_CAP 8192

static bool	next_line(FILE *file, char *line, size_t cap);
static void	split_line(char *line, char **name, char **value);
static double	text_double(const char *text, char **end);
static bool	text_whole(const char *text, const char *end);
static bool	value_equal(const char *a, const char *b);
static void	strip_right(char *line);

int	main(int argc, char **argv)
{
	FILE		*left;
	FILE		*right;
	char		line_a[DIFF_LINE_CAP];
	char		line_b[DIFF_LINE_CAP];
	char		*name_a;
	char		*value_a;
	char		*name_b;
	char		*value_b;
	unsigned long	number;
	bool		has_a;
	bool		has_b;

	if (argc != 3)
	{
		fprintf(stderr, "error: usage: tools/pin_diff A B\n");
		return (1);
	}
	left = fopen(argv[1], "r");
	right = fopen(argv[2], "r");
	if (left == NULL || right == NULL)
	{
		fprintf(stderr, "error: cannot open %s\n",
			left == NULL ? argv[1] : argv[2]);
		if (left != NULL)
			fclose(left);
		if (right != NULL)
			fclose(right);
		return (1);
	}
	number = 0;
	for (;;)
	{
		has_a = next_line(left, line_a, sizeof(line_a));
		has_b = next_line(right, line_b, sizeof(line_b));
		number++;
		if (!has_a && !has_b)
			break;
		if (!has_a)
		{
			split_line(line_b, &name_b, &value_b);
			printf("line %lu: <end of %s> != %s %s\n", number, argv[1],
				name_b, value_b);
			fclose(left);
			fclose(right);
			return (1);
		}
		if (!has_b)
		{
			split_line(line_a, &name_a, &value_a);
			printf("line %lu: %s %s != <end of %s>\n", number, name_a,
				value_a, argv[2]);
			fclose(left);
			fclose(right);
			return (1);
		}
		split_line(line_a, &name_a, &value_a);
		split_line(line_b, &name_b, &value_b);
		if (strcmp(name_a, name_b) != 0)
		{
			printf("line %lu: %s %s != %s %s\n", number, name_a,
				value_a, name_b, value_b);
			fclose(left);
			fclose(right);
			return (1);
		}
		if (!value_equal(value_a, value_b))
		{
			printf("line %lu: %s: %s != %s\n", number, name_a,
				value_a, value_b);
			fclose(left);
			fclose(right);
			return (1);
		}
	}
	fclose(left);
	fclose(right);
	return (0);
}

static bool	next_line(FILE *file, char *line, size_t cap)
{
	if (fgets(line, (int)cap, file) == NULL)
		return (false);
	if (strchr(line, '\n') == NULL && !feof(file))
	{
		fprintf(stderr, "error: a line is longer than %u bytes\n",
			(unsigned)cap);
		exit(1);
	}
	strip_right(line);
	return (true);
}

static void	strip_right(char *line)
{
	size_t	len;

	len = strlen(line);
	while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r'))
		line[--len] = '\0';
}

/* `name value`: the value is everything after the first space, as-is, so a
   name with a space in it survives */
static void	split_line(char *line, char **name, char **value)
{
	char	*space;

	*name = line;
	space = strchr(line, ' ');
	if (space == NULL)
	{
		*value = line + strlen(line);
		return;
	}
	*space = '\0';
	*value = space + 1;
}

static double	text_double(const char *text, char **end)
{
	if (strcmp(text, "inf_neg") == 0)
	{
		*end = (char *)text + 7;
		return (-INFINITY);
	}
	return (strtod(text, end));
}

static bool	text_whole(const char *text, const char *end)
{
	return (end != text && *end == '\0');
}

static bool	value_equal(const char *a, const char *b)
{
	char	*end_a;
	char	*end_b;
	double	value_a;
	double	value_b;

	if (strcmp(a, b) == 0)
		return (true);
	value_a = text_double(a, &end_a);
	value_b = text_double(b, &end_b);
	if (!text_whole(a, end_a) || !text_whole(b, end_b))
		return (false);
	return (value_a == value_b);
}
