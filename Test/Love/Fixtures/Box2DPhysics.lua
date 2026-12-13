-- Run against LOVE 11.5's real Box2D module. Both runtime states are alive
-- during the meter assertions in LoveRuntimeTests.cpp.
local p = require("love.physics")
assert(p == love.physics and p.getMeter() == 30)
p.setMeter(64)
local function near(actual, expected, epsilon)
	assert(math.abs(actual - expected) < (epsilon or 1e-5),
		("expected %g, got %g"):format(expected, actual))
end

-- Shapes retain their LOVE types and preserve configurable topology.
local circle = p.newCircleShape(3, 4, 8)
assert(circle:type() == "CircleShape" and circle:typeOf("Shape") and circle:typeOf("Object"))
assert(not circle:typeOf("PolygonShape") and circle:getChildCount() == 1)
assert(circle:testPoint(0, 0, 0, 3, 4) and not circle:testPoint(0, 0, 0, -10, 0))
circle:setPoint(5, 6)
circle:setRadius(9)
local cx, cy = circle:getPoint()
assert(cx == 5 and cy == 6 and circle:getRadius() == 9)
circle:setPoint(3, 4)
circle:setRadius(8)
local minx, miny, maxx, maxy = circle:computeAABB(0, 0, 0)
assert(minx == -5 and miny == -4 and maxx == 11 and maxy == 12)
local mx, my, mass, inertia = circle:computeMass(2)
assert(mx == 3 and my == 4 and inertia > 0)
near(mass, math.pi * 2 * (8/64)^2)
local nx, ny, fraction = circle:rayCast(-13, 4, 19, 4, 1, 0, 0, 0)
assert(nx == -1 and ny == 0 and fraction == 0.25)
local rectangle = p.newRectangleShape(20, 10)
assert(rectangle:getType() == "polygon" and rectangle:validate())
local points = {rectangle:getPoints()}
assert(#points == 8)
for i = 1, 8, 2 do assert(math.abs(points[i]) == 10 and math.abs(points[i+1]) == 5) end
assert(p.newPolygonShape({0,0,20,0,10,15}):validate())
assert(p.newPolygonShape(0,0,12,0,6,9):validate())
local edge = p.newEdgeShape(-20, 0, 20, 0)
edge:setPreviousVertex(-30, 5)
edge:setNextVertex(30, 5)
local px, py = edge:getPreviousVertex()
local qx, qy = edge:getNextVertex()
assert(px == -30 and py == 5 and qx == 30 and qy == 5)
local chain = p.newChainShape(false, {-20,0,0,-10,20,0})
assert(chain:getVertexCount() == 3 and chain:getChildCount() == 2)
assert(chain:getChildEdge(1):getType() == "edge")
local loop = p.newChainShape(true, 0,0,20,0,10,15)
assert(loop:getVertexCount() == 4 and loop:getChildCount() == 3)

local world = p.newWorld(0, 0, false)
local a = p.newBody(world, 0, 0, "dynamic")
local b = p.newBody(world, 15, 0, "static")
local fa = p.newFixture(a, p.newCircleShape(8), 2)
local fb = p.newFixture(b, p.newCircleShape(8), 0)
assert(world:getBodyCount() == 2 and world:getContactCount() == 0 and #world:getBodies() == 2)
assert(a:getWorld() == world and fa:getBody() == a and fa:getShape():getType() == "circle")
assert(#a:getFixtures() == 1 and a:getFixtures()[1] == fa and fa:getDensity() == 2)
local marker = {}
for _, obj in ipairs({a, fa}) do
	obj:setUserData(marker)
	assert(obj:getUserData() == marker)
	obj:setUserData(nil)
	assert(obj:getUserData() == nil)
end
fa:setFriction(0.6)
fa:setRestitution(0.4)
fa:setSensor(true)
near(fa:getFriction(), 0.6)
near(fa:getRestitution(), 0.4)
assert(fa:isSensor())
fa:setSensor(false)
fa:setFilterData(5, 10, -2)
local category, mask, group = fa:getFilterData()
assert(category == 5 and mask == 10 and group == -2)
fa:setFilterData(1, 65535, 0)
assert(fa:getGroupIndex() == 0)
a:setAngle(math.pi / 2)
local x, y = a:getWorldPoint(2, 3)
near(x, -3)
near(y, 2)
x, y = a:getLocalPoint(x, y)
near(x, 2)
near(y, 3)
a:setAngle(0)
a:setGravityScale(2)
assert(a:getGravityScale() == 2)
near(a:getMass(), mass)
local queried = {}
world:queryBoundingBox(-20, -20, 30, 20, function(f)
	queried[f] = true
	return true
end)
assert(queried[fa] and queried[fb])
local hits = {}
world:rayCast(-30, 0, 40, 0, function(f, _, _, _, _, t)
	assert(t > 0 and t < 1)
	hits[f] = true
	return -1
end)
assert(hits[fa] and hits[fb])

-- Real overlapping fixtures must deliver the same Contact through begin,
-- pre/post solve and end, then invalidate it when separated.
local first, begins, ends, pres, posts = nil, 0, 0, 0, 0
local function onBegin(f1, f2, contact)
	assert(world:isLocked() and ((f1 == fa and f2 == fb) or (f1 == fb and f2 == fa)))
	first, begins = contact, begins + 1
end
local function onEnd(_, _, contact)
	assert(contact == first and not contact:isDestroyed())
	ends = ends + 1
end
local function pre(_, _, contact)
	assert(contact == first and contact:isTouching())
	contact:setFriction(0.2)
	near(contact:getFriction(), 0.2)
	pres = pres + 1
end
local function post(_, _, contact, normal, tangent)
	assert(contact == first and normal >= 0 and type(tangent) == "number")
	posts = posts + 1
end
local filterCalls = 0
local function filter(f1, f2)
	assert((f1 == fa and f2 == fb) or (f1 == fb and f2 == fa))
	filterCalls = filterCalls + 1
	return true
end
assert(world:getContactFilter() == nil)
assert(not pcall(world.setContactFilter, world, 42))
world:setContactFilter(filter)
assert(world:getContactFilter() == filter)
world:setCallbacks(onBegin, onEnd, pre, post)
local c1, c2, c3, c4 = world:getCallbacks()
assert(c1 == onBegin and c2 == onEnd and c3 == pre and c4 == post)
world:update(1/60, 8, 3)
assert(filterCalls > 0 and begins == 1 and ends == 0 and pres > 0 and posts > 0)
assert(a:isTouching(b) and #a:getContacts() == 1 and #world:getContacts() == 1)
a:setPosition(-120, 0)
world:update(1/60, 8, 3)
assert(ends == 1 and first:isDestroyed() and not pcall(first.getFriction, first))
world:setCallbacks()
world:setContactFilter(nil)
assert(world:getContactFilter() == nil)
assert(not world:isLocked() and world:getContactCount() == 0)
a:setLinearVelocity(60, 0)
world:update(1/60, 8, 3)
near(a:getX(), -119)
world:setContactFilter(function() return false end)
a:setPosition(0, 0)
world:update(1/60, 8, 3)
world:update(1/60, 8, 3)
assert(world:getContactCount() == 0 and not a:isTouching(b))
fa:destroy()
assert(fa:isDestroyed() and not pcall(fa.getFriction, fa))
world:destroy()
assert(world:isDestroyed() and a:isDestroyed() and b:isDestroyed() and fb:isDestroyed())

-- Joint constructors, properties and ownership. A live graph is deliberately
-- retained through close so the native allocator check can detect leaks.
local joints = p.newWorld()
local anchor = p.newBody(joints, 0, 0, "static")
local body = p.newBody(joints, 64, 0, "dynamic")
local other = p.newBody(joints, 96, 0, "dynamic")
p.newFixture(body, p.newCircleShape(4), 1)
p.newFixture(other, p.newCircleShape(4), 1)
local revolute = p.newRevoluteJoint(anchor, body, 64, 0, false)
local prismatic = p.newPrismaticJoint(anchor, other, 96, 0, 1, 0, false)
local all = {
	revolute = revolute, prismatic = prismatic,
	distance = p.newDistanceJoint(body, other, 64, 0, 96, 0, true),
	gear = p.newGearJoint(revolute, prismatic, 2, true),
	friction = p.newFrictionJoint(body, other, 80, 0, true),
	weld = p.newWeldJoint(body, other, 80, 0, true),
	wheel = p.newWheelJoint(body, other, 64, 0, 1, 0, true),
	rope = p.newRopeJoint(body, other, 64, 0, 96, 0, 50, true),
	pulley = p.newPulleyJoint(body, other, 64, -64, 96, -64, 64, 0, 96, 0, 1, true),
	mouse = p.newMouseJoint(body, 64, 0),
	motor = p.newMotorJoint(body, other, 0.5, true),
}
assert(joints:getJointCount() == 11 and #joints:getJoints() == 11)
for name, joint in pairs(all) do
	assert(joint:getType() == name and joint:typeOf("Joint") and not joint:isDestroyed())
	joint:setUserData(marker)
	assert(joint:getUserData() == marker)
end
all.gear:setRatio(1.5)
near(all.gear:getRatio(), 1.5)
local inputA, inputB = all.gear:getJoints()
assert(inputA == revolute and inputB == prismatic)
all.distance:setLength(36)
near(all.distance:getLength(), 36)
all.rope:setMaxLength(72)
near(all.rope:getMaxLength(), 72)
all.motor:setCorrectionFactor(0.25)
near(all.motor:getCorrectionFactor(), 0.25)
all.mouse:setTarget(80, 10)
local tx, ty = all.mouse:getTarget()
assert(tx == 80 and ty == 10)
prismatic:setLimits(-8, 8)
prismatic:setLimitsEnabled(true)
assert(prismatic:areLimitsEnabled())
revolute:setMotorEnabled(true)
revolute:setMotorSpeed(0.75)
near(revolute:getMotorSpeed(), 0.75)
all.friction:setMaxForce(200)
near(all.friction:getMaxForce(), 200)
all.wheel:setSpringFrequency(5)
near(all.wheel:getSpringFrequency(), 5)
all.weld:setDampingRatio(0.25)
near(all.weld:getDampingRatio(), 0.25)
near(all.pulley:getRatio(), 1)
all.gear:destroy()
assert(all.gear:isDestroyed() and not pcall(all.gear.getType, all.gear))
body:destroy()
assert(all.distance:isDestroyed() and revolute:isDestroyed() and not other:isDestroyed())
joints:destroy()
assert(prismatic:isDestroyed() and other:isDestroyed())

local kept = p.newWorld()
local actor = p.newBody(kept, 64, 0, "dynamic")
local ground = p.newBody(kept, 0, 0, "static")
local shape = p.newCircleShape(4)
local fixture = p.newFixture(actor, shape, 1)
local joint = p.newDistanceJoint(actor, ground, 64, 0, 0, 0, false)
assert(actor:release() and ground:release() and shape:release())
collectgarbage("collect")
retainedBody = fixture:getBody()
retainedWorld = kept
assert(retainedBody:getX() == 64 and fixture:getShape():getRadius() == 4)
local keptActor, keptGround = joint:getBodies()
assert(keptActor == retainedBody and keptGround:getX() == 0)
