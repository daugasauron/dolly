/* ran.c: see ran.h. */
#include "ran.h"
#include "city.h"

#include <stdio.h>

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
