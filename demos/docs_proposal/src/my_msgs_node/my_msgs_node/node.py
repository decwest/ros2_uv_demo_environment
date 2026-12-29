import sys

import rclpy
import serial  # installed only in the virtual environment
from my_msgs.msg import Num  # built in this workspace


def main():
    rclpy.init()
    node = rclpy.create_node("my_msgs_node")
    node.create_publisher(Num, "num", 1).publish(Num(num=1))
    print("NODE-OK", sys.executable, serial.__file__, flush=True)
    node.destroy_node()
    rclpy.shutdown()
