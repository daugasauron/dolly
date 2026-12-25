/* ran.c: see ran.h. */
#include "ran.h"
#include "city.h"

#include <stdio.h>
#include <unistd.h>

static struct
{
	const char* file;
	const struct function* table;
	unsigned char* flags;
} files[128];
static int file_count, count;
static unsigned char* flags[FUNCTIONS];

void ran_add( const char* file, const struct function* table, unsigned char* of )
{
	if ( file_count == 128 ) return;
	files[file_count].file = file, files[file_count].table = table, files[file_count++].flags = of;
}

int ran_list( const char* path )
{
	FILE* out = fopen( path, "w" );
	if ( !out ) return 0;
	for ( int i = 0; i < file_count; ++i )
		for ( int k = 0; files[i].table[k].from && count < FUNCTIONS; ++k )
		{
			flags[count++] = &files[i].flags[k];
			fprintf( out, "%s %d %d\n", files[i].file, files[i].table[k].from, files[i].table[k].to );
		}
	return fclose( out ) ? 0 : count;
}

void ran_now( unsigned char* ran )
{
	for ( int i = 0; i < count; ++i ) ran[i] = *flags[i], *flags[i] = 0;
}

int ran_says;
static long said_from, said_every, events;
static struct
{
	const char* file;
	int line;
} open_ones[512];
static int depth;

void ran_aloud( long from, long every )
{
	said_from = from, said_every = every, ran_says = 1;
}

static void say( void )
{
	if ( ++events < said_from || ( events - said_from ) % said_every || !depth || depth > 512 ) return;
	char line[96];
	const int size = snprintf( line, sizeof line, "%ld %s %d\n", events, open_ones[depth - 1].file, open_ones[depth - 1].line );
	if ( write( STDOUT_FILENO, line, (size_t)size ) != size ) _exit( 1 );
}

int ran_enter( const char* file, int line )
{
	if ( depth++ < 512 ) open_ones[depth - 1].file = file, open_ones[depth - 1].line = line;
	say();
	return 1;
}

void ran_leave( const int* in )
{
	if ( !*in ) return;
	depth--;
	say();
}
