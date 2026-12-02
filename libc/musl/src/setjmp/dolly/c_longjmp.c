/* The exception longjmp throws (rt.c): its one value, a pointer. A tag has
 * no C spelling, and Dolly's cc assembles no .S file: module assembly, as
 * upstream libunwind defines __cpp_exception. */
__asm__(
	".globl __c_longjmp\n"
	".tagtype __c_longjmp i64\n"
	"__c_longjmp:\n");
