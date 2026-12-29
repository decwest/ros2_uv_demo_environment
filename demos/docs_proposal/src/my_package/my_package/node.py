import sys

import rclpy
import serial  # installed only in the virtual environment


def main():
    rclpy.init()
    node = rclpy.create_node("my_node")
    print("NODE-OK", sys.executable, serial.__file__, flush=True)
    node.destroy_node()
    rclpy.shutdown()
