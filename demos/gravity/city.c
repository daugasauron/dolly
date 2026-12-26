/* city.c: the world of this city. Every brick you see is a body of Box3D's, and this program steps them. It reads what is
   there from a file, then writes where each brick is, sixty times a second, and does what it is told over standard input. */
#include "box3d/box3d.h"
#include "city.h"
#include "ran.h"

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>

enum { WORKERS = 4, SUBSTEPS = 4 };

static struct body bodies[MOST];
static b3BodyId ids[MOST];
static struct frame frame = { .magic = MAGIC };
static unsigned char ran[FUNCTIONS];
static b3WorldId world;

static void add( int i )
{
	const struct body* b = &bodies[i];
	if ( B3_IS_NON_NULL( ids[i] ) ) b3DestroyBody( ids[i] );
	ids[i] = b3_nullBodyId;
	if ( b->half[0] == 0.0f ) return;
	b3BodyDef def = b3DefaultBodyDef();
	def.type = b3_dynamicBody;
	def.position = (b3Vec3){ b->at[0], b->at[1], b->at[2] };
	def.rotation = (b3Quat){ { b->turn[0], b->turn[1], b->turn[2] }, b->turn[3] };
	def.linearVelocity = (b3Vec3){ b->speed[0], b->speed[1], b->speed[2] };
	def.angularVelocity = (b3Vec3){ b->spin[0], b->spin[1], b->spin[2] };
	def.isBullet = b->half[1] == 0.0f;
	def.sleepThreshold = 0.12f;
	ids[i] = b3CreateBody( world, &def );

	b3ShapeDef shape = b3DefaultShapeDef();
	if ( b->half[1] == 0.0f )
	{
		/* A ball: iron, five times as heavy as stone. */
		b3Sphere ball = { { 0.0f, 0.0f, 0.0f }, b->half[0] };
		shape.density *= 5.0f;
		b3CreateSphereShape( ids[i], &shape, &ball );
		return;
	}
	b3BoxHull brick = b3MakeBoxHull( b->half[0], b->half[1], b->half[2] );
	b3CreateHullShape( ids[i], &shape, &brick.base );
}

static void add_ground( void )
{
	b3BodyDef def = b3DefaultBodyDef();
	def.position = (b3Vec3){ 0.0f, -5.0f, 0.0f };
	b3BoxHull slab = b3MakeBoxHull( 400.0f, 5.0f, 400.0f );
	b3ShapeDef shape = b3DefaultShapeDef();
	b3CreateHullShape( b3CreateBody( world, &def ), &shape, &slab.base );
}

static void look( void )
{
	frame.awake = 0;
	for ( int i = 0; i < frame.count; ++i )
	{
		struct body* b = &bodies[i];
		if ( B3_IS_NULL( ids[i] ) ) continue;
		b3Pos p = b3Body_GetPosition( ids[i] );
		b3Quat q = b3Body_GetRotation( ids[i] );
		b3Vec3 v = b3Body_GetLinearVelocity( ids[i] );
		b3Vec3 w = b3Body_GetAngularVelocity( ids[i] );
		b->at[0] = p.x, b->at[1] = p.y, b->at[2] = p.z;
		b->turn[0] = q.v.x, b->turn[1] = q.v.y, b->turn[2] = q.v.z, b->turn[3] = q.s;
		b->speed[0] = v.x, b->speed[1] = v.y, b->speed[2] = v.z;
		b->spin[0] = w.x, b->spin[1] = w.y, b->spin[2] = w.z;
		frame.awake += b3Body_IsAwake( ids[i] );
	}
}

static int tell( const void* data, size_t size )
{
	for ( const char* at = data; size > 0; )
	{
		ssize_t n = write( STDOUT_FILENO, at, size );
		if ( n < 0 && errno == EINTR ) continue;
		if ( n <= 0 ) return 0;
		at += n, size -= (size_t)n;
	}
	return 1;
}

/* Orders, as they come: 0 once nobody is left to give them. */
static int listen( void )
{
	static struct order order;
	static size_t size;
	struct pollfd in = { .fd = STDIN_FILENO, .events = POLLIN };
	while ( poll( &in, 1, 0 ) > 0 )
	{
		ssize_t n = read( STDIN_FILENO, (char*)&order + size, sizeof order - size );
		if ( n <= 0 ) return 0;
		size += (size_t)n;
		if ( size < sizeof order ) continue;
		size = 0, frame.heard++;
		if ( order.at < 0 || order.at >= MOST ) continue;
		if ( order.at >= frame.count ) frame.count = order.at + 1;
		bodies[order.at] = order.body;
		add( order.at );
	}
	return 1;
}

int main( int argc, char** argv )
{
	int file = argc > 1 ? open( argv[1], O_RDONLY ) : -1;
	ssize_t size = file < 0 ? -1 : read( file, bodies, sizeof bodies );
	if ( size < 0 ) return perror( "city: its bodies" ), 1;
	frame.count = (int)( size / (ssize_t)sizeof( struct body ) );

	b3WorldDef def = b3DefaultWorldDef();
	def.workerCount = WORKERS;
	world = b3CreateWorld( &def );
	add_ground();
	for ( int i = 0; i < frame.count; ++i ) add( i );
	if ( argc > 2 ) frame.functions = ran_list( argv[2] );

	/* The clock says how many steps are due, so that a slow reader costs pictures and no time. */
	uint64_t clock = b3GetTicks();
	float owed = 0.0f;
	while ( listen() )
	{
		int steps = 0;
		for ( ; steps == 0 || ( owed >= 1000.0f / 60.0f && steps < 6 ); ++steps )
		{
			b3World_Step( world, 1.0f / 60.0f, SUBSTEPS );
			owed -= 1000.0f / 60.0f;
		}
		look();
		ran_now( ran );
		if ( !tell( &frame, sizeof frame ) || !tell( bodies, (size_t)frame.count * sizeof( struct body ) ) || !tell( ran, (size_t)frame.functions ) ) break;
		owed += b3GetMillisecondsAndReset( &clock );
		if ( owed > 100.0f ) owed = 100.0f;
		if ( owed < 1000.0f / 60.0f ) nanosleep( &(struct timespec){ 0, (long)( ( 1000.0f / 60.0f - owed ) * 1e6f ) }, NULL );
	}
	return 0;
}
