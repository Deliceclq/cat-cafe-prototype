"""Bake Sumi's 3D poses into rest-coordinate passes for pack.py.
Run in Blender 4.5 background mode with Sumi.blend open. No scene is saved.
"""
import bpy
from math import cos, sin, radians, pi
from mathutils import Vector
from pathlib import Path
import numpy as np
import sys

out = Path(sys.argv[sys.argv.index('--') + 1]).resolve()
out.mkdir(parents=True, exist_ok=True)
only = sys.argv[sys.argv.index('--') + 2:]
scene = bpy.context.scene
body = scene.objects['Body | Chest to tail']
head = scene.objects['Head | pivot']
cap = scene.objects['Head | Ears and cheeks']
for eye in head.children:
    if eye != cap:
        # pack.py paints the eye shape on the actual cheek surface, including
        # closed eyelids, without relying on overlapping geometry at the rim.
        eye.hide_render = True
scene.use_nodes = False
scene.cycles.samples = 1
scene.cycles.filter_width = .06
scene.render.image_settings.file_format = 'OPEN_EXR'
scene.render.image_settings.color_depth = '32'
scene.render.image_settings.color_mode = 'RGBA'
scene.render.image_settings.exr_codec = 'ZIP'
scene.render.film_transparent = True
scene.render.use_persistent_data = True
camera = scene.camera

def rest(obj, layer):
    mesh = obj.data
    xyz = np.empty((len(mesh.vertices),3), dtype='f')
    mesh.vertices.foreach_get('co', xyz.ravel())
    xyz += np.array(obj.location)
    # Static coordinates follow the deforming torso, so fur never slides
    # across the surface. Positive offsets also carry the head/body ID.
    attr = mesh.attributes.new('rest_xyz', 'FLOAT_VECTOR', 'POINT')
    attr.data.foreach_set('vector', (xyz + np.array([layer,2,0],dtype='f')).ravel())
    mat = obj.active_material
    nodes = mat.node_tree.nodes
    nodes.clear()
    color = nodes.new('ShaderNodeAttribute')
    color.attribute_name = 'rest_xyz'
    emission = nodes.new('ShaderNodeEmission')
    output = nodes.new('ShaderNodeOutputMaterial')
    mat.node_tree.links.new(color.outputs['Vector'],emission.inputs['Color'])
    mat.node_tree.links.new(emission.outputs[0],output.inputs['Surface'])
    return xyz.T

x,y,z = rest(body,1.0)
rest(cap,4.0)
neutral = head.location.copy()
tau = 2*pi

def smooth(a,b,x):
    t = np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)

def pose(i):
    # Slots are shared with cat_sprite.gd. Rise poses are reversible.
    portrait = i == 28
    walk = 15 <= i < 23
    sleep = i in (5,6)
    pet = 11 <= i < 15
    groom = 7 <= i < 11
    turn = 23 <= i <= 27
    # One-shot actions. Stretch and head tilts play backwards to settle.
    stretch = [.15,.38,.62,.86,1.][i-29] if 29<=i<34 else 0.
    peek = [.48,1.,-.42,-.89][i-34] if 34<=i<38 else 0.
    chase = 38<=i<50
    jump = 50<=i<56
    spin = (i-37)/13 if chase else 0.
    spring = min(1., sin(spin*pi)*2.3)
    rise = (i-22)/6 if turn else float(walk or jump)+.9*spring+.78*stretch
    idle = 1-rise
    sit = 0. if portrait else idle
    phase = (i-15)/8 if walk else (spin*2 if chase else 0.)
    theta = tau*phase
    sway = [0, .48, .06, -.5, -.34][i] if i < 5 else 0.
    rub = [.08,.51,1,.68][i-11] if pet else 0.
    lick = [.2,1,.58,.86][i-7] if groom else 0.
    bounce = -.048*cos(2*theta-.65) if walk else .0
    # Anchored paws. During contact the leg travels linearly opposite the
    # room step. Swing returns on an arc. Right/left contacts are half a
    # cycle apart, with the hind foot leading its ipsilateral forefoot.
    fore = smooth(.12,-.2,y)
    leg = smooth(.93,.275,z)
    lateral = smooth(-.12,.12,x)
    tail = smooth(.53,.82,y)*smooth(.91,1.34,z)
    X,Y,Z = x.copy(),y.copy(),z.copy()
    if walk or turn or chase:
        for front, mask in ((True,fore),(False,1-fore)):
            for side,weight in ((1,lateral),(-1,1-lateral)):
                t = (phase + (0 if side==1 else .5) + (0 if front else .28))%1
                arc = max(0, (t-.54)/.46)
                offset = (t-.27) if t<=.54 else .27*cos(pi*arc)
                strength = rise**2 * mask*weight
                Y += strength*leg*offset*1.15
                Z += strength*leg*sin(pi*arc)**2*.171
                X += strength*leg*sin(pi*arc)**2*.028*side
        X += .037*rise*sin(theta)*(1-leg)
        Z += bounce*(1-leg)
    # Settle onto the haunches and tuck the hind feet as the back curves.
    rump = smooth(-.6,.43,y)
    Y += sit*(.34*fore - .23*rump - .32*leg*(1-fore))
    Z -= sit*(.498*rump + .035*fore)*smooth(.08,.94,z)
    X += sit*rump*(1-tail)*x*.28
    # Lower the volume where the neck meets the chin to keep it clear of the ears.
    neck = (1-tail)*smooth(.13,-.53,y)
    Z -= neck*smooth(1.04,1.9,z)*(.33+.22*lick)
    # Head tilt, raised paw, and a muzzle rub against the paw.
    paw = (1-lateral)*fore*leg
    Z += paw*(.818*lick+.16*rub)
    Y -= paw*(.715*lick+.06*rub)
    X -= paw*.126*lick
    pitch = -8 - 2*idle - 19*rub + 13*lick + 1.35*cos(theta*2)*rise
    tilt = -3.5 + sway*3 - 8*rub + 14*lick + 2*rise*sin(theta)
    yaw = -3*idle - 20*rise + 10*rub - 12*lick + sway*5
    hx = -.085*lick + .04*rise*sin(theta)
    hy = .31*sit - .08*lick
    hz = -.04*idle + .033*rub - .175*lick + .8*bounce
    if stretch:
        # Lower the shoulders between the front paws. Their toes stay on
        # the floor as the front legs reach out and the hips rise.
        Y -= fore * stretch * (.26 + .49*leg)
        Z -= stretch * fore * smooth(.06,.87,z) * .57
        X += fore*leg*stretch*x*.32
        hy -= .335*stretch
        hz -= .835*stretch
        pitch += 12*stretch
        tilt += 4*stretch
        yaw -= 8*stretch
    if peek:
        yaw -= 23*peek
        hx += .19*peek
        tilt += 25*peek
        pitch -= 8*abs(peek)
        hz -= .045*abs(peek)
    if chase:
        # Take a tight playful turn. Curve the body and look back at the
        # tail while the two pairs of feet push off the floor in turn.
        X += spring*(y*y*.38 - .12)
        yaw += spring*67
        tilt -= spring*8
        hx -= .13*spring
        hz += .07*sin(spin*4*pi)**2
        pitch += 8*spring
    if jump:
        # Compress with feet planted, push off the hind paws, then tuck
        # the back legs until the forepaws reach for the landing surface.
        # Translation of the whole animal is ballistic in room_cats.gd.
        squat, slope, reach, tuck, trail, lift, nod = [
            (.18,  .04, .04, .00, .00, .00,  5),
            (.39,  .08, .10, .00, .00, .00, 10),
            (.06,  .31, .30, .00, .25, .35, 14),
            (.02,  .13, .32, .49, .08, .30,  4),
            (.03, -.19, .33, .37, .00, .02, -7),
            (.30, -.12, .14, .15, .00, .00, -5),
        ][i-50]
        weight = smooth(.02,.85,z)
        Z += (-squat - slope * np.clip(y*1.6,-1,1))*weight
        Z += leg*(fore*lift + (1-fore)*tuck)
        Y += leg*((1-fore)*(trail - .65*tuck) - fore*reach)
        Y += weight*fore*(.10*squat - .22*reach)
        hy += .10*squat - .22*reach
        hz += -squat + slope*.85
        pitch -= nod
        yaw -= 4
        # Counterbalance the pitch with a backward tail sweep.
        sweep = tail*smooth(1.18,2.56,z)
        Y += sweep*(.05 + .13*(trail+tuck))
        X += sweep*(.10 + .14*(trail+tuck))
        Z -= sweep*(.14 + .95*(trail+tuck))
    if portrait:
        hy,hz,pitch = 0,0,-4
    if sleep:
        # A loaf pose. Keep the paw contact plane, bring the chin down.
        Z = np.maximum(0, .57*z-.121*smooth(.0,.7,z)) - smooth(1.1,1.8,z)*neck*.33
        Y = y*.74 + .025
        X = x*1.11
        hx,hy,hz = -.05,-.038,-.956+.026*(i-5)
        pitch,tilt,yaw = -11,-17,-12
    # Bend the tail around the flank when resting. The line follows a
    # curved centre path, and the cross section rotates with the tangent.
    u = np.clip((z-1.18)/1.34,0,1)
    bend = 0. if portrait else idle + .64*spring
    def tail_angle(t):
        if sleep:
            return -2.36 + 2.84*t
        return bend*(-2.21 + 2.43*t + .33*sway - .14*rub + .1*lick)
    angle = tail_angle(u)
    # Integrate the tail centre line with the same angle as the tube.
    grid = np.linspace(0,1,64)
    a = tail_angle(grid)
    dx = np.interp(u,grid,np.cumsum(np.sin(a))*(1.46/64))
    dz = np.interp(u,grid,np.cumsum(np.cos(a)-1)*(1.46/64))
    cx = np.interp(z,[1.16,1.37,1.61,1.88,2.15,2.52],[-.146,-.26,-.31,-.35,-.375,-.407])
    radial = x-cx
    X += tail*(dx*.82+radial*(np.cos(angle)-1)+.12*rise*u*np.sin(theta-u*1.1))
    Z += tail*(dz-radial*np.sin(angle)-.154*bend*u)
    Y += tail*(-.29*u*bend+.13*rise*u*np.cos(theta+.5))
    if turn:
        # Swing the lifted tip behind the spine on the two frames straddling
        # the change of direction in prepare_walk/rest. Both flips stay centred.
        sweep = [.65,.81,.49,.24,.06][i-23]
        X += tail*sweep*(.25-X)
        Y += tail*sweep*.45
    if sleep:
        Z += tail*(z*.43-.41-.255*u)
        Y -= tail*.09*u
    Z = np.maximum(0,Z)
    xyz = (np.column_stack([X,Y,Z])-np.array(body.location)).astype('f')
    body.data.vertices.foreach_set('co',xyz.ravel())
    body.data.update()
    head.location = neutral+Vector((hx,hy,hz))
    head.rotation_euler = tuple(map(radians,(pitch,tilt,yaw)))
    # The pivot, ground plane and orthographic scale stay fixed through the
    # entire stride. Centre the resting pose at the first turn frame.
    az = -9 - 44*rise
    if chase:
        az = -9 - 360*spin
    if peek:
        az = -9 - 6*peek
    if turn:
        az = [-4,-11,-23,-35,-46][i-23]
    if portrait:
        az = -26
        head.rotation_euler.z = radians(-10)
    el = 12 if portrait else 17
    ray = Vector((sin(radians(az))*cos(radians(el)),-cos(radians(az))*cos(radians(el)),sin(radians(el))))
    rot = (-ray).to_track_quat('-Z','Y')
    camera.rotation_euler = rot.to_euler()
    right = rot@Vector((1,0,0))
    up = rot@Vector((0,1,0))
    # Frame size is 200 x 184 and the floor anchor is (92,162).
    camera.location = ray*12 + right*(8/52-.103*idle + (.117 if i in (23,24) else 0)) + up*(66/52)
    camera.data.ortho_scale = 200/52
    scene.render.resolution_x = 200 * (8 if portrait else 4)
    scene.render.resolution_y = 184 * (8 if portrait else 4)
    scene.render.filepath = str(out / 'pass.exr')
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(scene.render.filepath,check_existing=False)
    buf = np.empty((img.size[1],img.size[0],4),dtype='f')
    img.pixels.foreach_get(buf.ravel())
    bpy.data.images.remove(img)
    np.savez_compressed(out / ('pose%02d.npz'%i),xyz=buf[::-1,:,:3].astype('f2'), alpha=(buf[::-1,:,3]>.5))
    print('BAKED',i,flush=True)

for i in (map(int,only) if only else range(56)):
    pose(i)
