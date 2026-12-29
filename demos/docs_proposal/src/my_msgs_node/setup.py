from setuptools import setup

setup(
    name="my_msgs_node",
    version="0.1.0",
    packages=["my_msgs_node"],
    data_files=[
        ("share/ament_index/resource_index/packages", ["resource/my_msgs_node"]),
        ("share/my_msgs_node", ["package.xml"]),
    ],
    install_requires=["setuptools"],
    zip_safe=True,
    maintainer="Decwest",
    maintainer_email="fumiyaonishi1016@gmail.com",
    description="Node that imports a Python package installed in the virtual environment",
    license="Apache-2.0",
    entry_points={"console_scripts": ["node = my_msgs_node.node:main"]},
)
