/* ran.h: which functions of the engine ran since it was last asked. `functions` writes the flags into a copy of each file. */
#pragma once
struct function
{
	int from, to; /* Its lines. */
};
void ran_add( const char* file, const struct function* table, unsigned char* flags );
int ran_list( const char* path );   /* Writes `FILE FROM TO` a line, and says how many. */
void ran_now( unsigned char* ran ); /* One byte each: 1 where it ran since the last call. */
