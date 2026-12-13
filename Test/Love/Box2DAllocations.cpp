// SPDX-License-Identifier: MIT
#include <Box2D/Common/b2Settings.h>
#include <atomic>

// b2Settings.cpp builds under these aliases. Preserve its real allocator.
void* loveTestAlloc(int32 size);
void loveTestFree(void* ptr);
static std::atomic<int> allocations{0};

void* b2Alloc(int32 size)
{
	void* ptr = loveTestAlloc(size);
	if (ptr) ++allocations;
	return ptr;
}

void b2Free(void* ptr)
{
	if (ptr) --allocations;
	loveTestFree(ptr);
}

int loveTestOutstandingAllocations()
{
	return allocations.load();
}
