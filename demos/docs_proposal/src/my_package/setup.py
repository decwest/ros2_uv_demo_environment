from setuptools import setup

setup(
    name="my_package",
    version="0.1.0",
    packages=["my_package"],
    data_files=[
        ("share/ament_index/resource_index/packages", ["resource/my_package"]),
        ("share/my_package", ["package.xml"]),
    ],
    install_requires=["setuptools"],
    zip_safe=True,
    maintainer="Decwest",
    maintainer_email="fumiyaonishi1016@gmail.com",
    description="Node that imports a Python package installed in the virtual environment",
    license="Apache-2.0",
    entry_points={"console_scripts": ["node = my_package.node:main"]},
)
