# A program that asks for the GPU first: without gpu@0 there is none, and the context raises.
from max.gpu.host import DeviceContext


def main():
    var count = DeviceContext.number_of_devices()
    try:
        var ctx = DeviceContext()
        print("MOJO-DEVICES", count, ctx.name())
    except e:
        print("MOJO-DEVICES", count, "none:", e)
