/* ran.h: which functions of the engine ran since it was last asked. `functions` writes the flags into a copy of each file. */
#pragma once
struct function
{
	int from, to; /* Its lines. */
};
void ran_add( const char* file, const struct function* table, unsigned char* flags );
int ran_list( const char* path );   /* Writes `FILE FROM TO` a line, and says how many. */
void ran_now( unsigned char* ran ); /* One byte each: 1 where it ran since the last call. */

/* To find where an engine fell, it is built with RAN_ALOUD and run again by one worker: from the FROMth time a function is entered or left on, each
   EVERYth time, it writes `N FILE LINE`, the function that it is in then. The last line of an engine that falls is where. */
void ran_aloud( long from, long every );
extern int ran_says;
int ran_enter( const char* file, int line );
void ran_leave( const int* in );
#ifdef RAN_ALOUD
#define RAN_IN( file, line ) __attribute__( ( cleanup( ran_leave ) ) ) const int ran_in = ran_says ? ran_enter( file, line ) : 0
#else
#define RAN_IN( file, line )
#endif
