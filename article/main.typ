#import "impl.typ": template
#import "@preview/physica:0.9.3"

#show: template.with(
  title: [IoT-Based Flood Risk Monitoring and Emergency Response System Using Multi-Sensor Integration and Cloud Computing],
  authors: (
    (
      name: "Safaa Najah Saud Al-Humairi",
      department: "Faculty of Information Sciences and Engineering,",
      institution: "Management and Science University,",
      city: "Shah Alam,",
      country: "Malaysia;",
      mail: "safaa_najah@msu.edu.my",
    ),
    (
      name: "Kittipong Prasompong",
      department: "Department of Computer Engineering, Faculty of Engineering,",
      institution: "Kasetsart University Sriracha Campus,",
      city: "Chonburi,",
      country: "Thailand;",
      mail: "kititpong.pras@ku.th",
    ),
    (
      name: "Patploy Nithiwanich",
      department: "Department of Computer Engineering, Faculty of Engineering,",
      institution: "Kasetsart University Sriracha Campus,",
      city: "Chonburi,",
      country: "Thailand;",
      mail: "patploy.n@ku.th",
    ),
  ),
  received_date: (
    year: 2026,
    month: "February",
    day: 26,
  ),
  revised_date: (
    year: 2026,
    month: "February",
    day: 26,
  ),
  accepted_date: (
    year: 2026,
    month: "February",
    day: 26,
  ),
  published_date: (
    year: 2026,
    month: "February",
    day: 26,
  ),
  keywords: (
    "Flood risk monitoring", 
    "Internet of Things",
    "sensors",
    "system architecture",
    "emergency response system",
    "cloud computing",
    "MQTT communication protocol",
    "Golang",
    "Flutter",
    "TypeScript",
    "PostgreSQL",
    "Raspberry Pi",
    "Firebase",
  ),
  doi: "<doi>",
  abstract: [
  Floods are among the most destructive and recurrent natural disasters worldwide, causing significant economic losses, infrastructure damage, and human casualties. Therefore, improving flood risk monitoring and management is essential for enhancing disaster preparedness and emergency response effectiveness. The integration of Internet of Things (IoT) technologies, particularly Raspberry Pi–based architectures, has emerged as a promising approach for real-time environmental monitoring.
  This study presents the design and implementation of an IoT-based flood monitoring system capable of continuously collecting environmental data from multiple sensors deployed in flood-prone areas. The system integrates air quality, temperature, humidity, ultrasonic water level, and rainfall sensors to provide comprehensive environmental monitoring. Data transmission is performed using the MQTT communication protocol, enabling lightweight, reliable, and efficient communication between edge devices and cloud infrastructure.
  The proposed architecture includes a cloud-based backend developed using Golang and PostgreSQL for data processing and long-term storage, combined with Firebase Realtime Database for instant data synchronization with client applications. A TypeScript-based web portal and a Flutter-based mobile application provide real-time data visualization, monitoring dashboards, and emergency alert notifications.
  The system enhances emergency response capabilities by delivering timely event-driven alerts and supporting coordinated actions during flood events. Furthermore, the architecture is designed to be scalable and extensible, enabling future integration of advanced analytical technologies such as computer vision and machine learning directly on Raspberry Pi nodes to improve flood prediction accuracy and early warning capabilities. Overall, the proposed framework contributes to improved disaster resilience through real-time monitoring, early detection, and data-driven flood management strategies.
  ],
)
//
= 1. Introduction
  Floods are among the most devastating and frequently occurring natural disasters worldwide, resulting in significant economic losses, infrastructure damage, and human casualties. Consequently, effective flood risk monitoring and management are essential for improving disaster preparedness, enabling early warning systems, and supporting coordinated emergency responses. Recent advances in Internet of Things (IoT) technologies have enabled the deployment of decentralized environmental monitoring networks capable of collecting real-time data from flood-prone regions. IoT-based monitoring systems provide continuous environmental data streams, enhancing situational awareness and enabling faster response during flood events.
  This study is the result of a collaborative initiative between Kasetsart University Sriracha Campus and Management and Science University to develop an IoT-Based Flood Risk Monitoring and Emergency Response System using multi-sensor integration and cloud computing, referred to as FRMS. The system focuses on integrating IoT sensing devices with user interfaces to support continuous flood monitoring and coordinated emergency management. The FRMS platform integrates multiple environmental sensors—including water level, rainfall detection, temperature, humidity, pressure, and air quality sensors—into a unified monitoring system designed for flood-prone areas. Sensor data are transmitted using the MQTT protocol, which provides efficient and reliable communication between edge devices and cloud-based infrastructure. Laboratory-based tests demonstrate that the system achieves near real-time performance, with an average latency of approximately two seconds from data acquisition to user interface display.
  Despite advances in monitoring technologies, many communities—particularly in rural and flood-prone areas—still face significant challenges due to limited access to reliable flood monitoring information. Previous studies indicate that residents in such regions often experience reduced situational awareness and delayed response during flood events due to insufficient real-time data availability. In many cases, the lack of dependable monitoring infrastructure leads to disruptions in emergency response operations and disaster mitigation efforts. Furthermore, limited access to monitoring technologies has restricted community participation in water resource management and disaster preparedness initiatives. These challenges highlight the need for affordable and user-friendly monitoring systems that provide continuous real-time environmental information.
  To address these challenges, recent research has explored the deployment of cost-effective IoT sensor networks for environmental monitoring in underserved regions. For example, ultrasonic sensors for water level measurement, combined with low-power microcontrollers and cellular connectivity such as portable 3G WiFi modules, have been proposed as practical solutions in areas lacking dedicated IoT networks such as LoRa. These systems enable continuous and high-frequency data collection, providing detailed location-specific environmental information. Such localized monitoring is particularly valuable for early flood detection and accurate flood assessment, especially in agricultural and aquaculture areas where satellite-based remote sensing may lack sufficient resolution.
  Building upon these approaches, the proposed FRMS architecture integrates multi-sensor IoT devices with a cloud-based backend infrastructure to enable real-time monitoring and emergency coordination. The backend system utilizes Golang and PostgreSQL for data processing and storage, while Firebase Realtime Database supports instantaneous data synchronization with client applications. A TypeScript-based web platform and a Flutter-based mobile application provide data visualization dashboards, monitoring tools, and alert notifications for authorities and local communities. By combining continuous sensing, cloud computing, and multi-platform accessibility, the system aims to enhance community awareness and improve response coordination during flood emergencies.
  Unlike previous studies that primarily focus on developing custom sensor hardware, this research emphasizes the integration of widely available, low-cost IoT sensors within a scalable monitoring and emergency response platform. The primary objective is to develop a reliable and accessible system that supports proactive flood management and encourages participation from local communities and volunteer organizations. Additionally, the system architecture is designed to support future extensions, including the integration of advanced analytical techniques such as computer vision and machine learning directly on Raspberry Pi devices to further enhance predictive accuracy and early warning capabilities.


= 2. Materials and Methods
To effectively monitor flood risks in flood-prone areas, this study integrates low-cost Internet of Things (IoT)-based environmental sensors. The proposed approach involves deploying sensors across multiple monitoring stations to collect comprehensive water-level and environmental data within the target area. The collected data are visualized through both mobile and web applications and processed using a rule-based alert mechanism.
By combining sensor-based measurements with rule-based analysis implemented both locally on the Raspberry Pi device and on the cloud server alert engine, the system provides a cost-effective and automated alternative to traditional flood monitoring methods. The following sections describe the overall system architecture, the sensor deployment strategy, the interaction between software and hardware components, the data transmission mechanisms, and the visualization techniques used in this study.
Figure 1. illustrates the overall architecture designed for this project. The IoT-based monitoring station consists of a Raspberry Pi integrated with multiple environmental sensors, including the MQ-4 gas sensor, BME280 environmental sensor, DHT22 temperature and humidity sensor, JSN-SR04T ultrasonic water-level sensor, and the MH-RD raindrop sensor module. These sensors continuously collect environmental and water-level data from the surrounding environment. The Raspberry Pi processes the collected data locally and displays the current status on an LED display using Node-RED at the device level.
The collected sensor data are transmitted to a cloud server implemented using the Golang programming language. The server acts as a data listener subscribing to specific MQTT topics in the format: `<broker_url>/<sensor_id>/{configure, telemetry}` using the Message Queuing Telemetry Transport (MQTT) protocol. The server also functions as an API interface and integrates external data sources, such as the OpenWeather API, to obtain precipitation data layers for map visualization and additional environmental information used in the weather dashboard.
The cloud architecture processes the received sensor data to determine flood risk levels based on predefined thresholds. The processed data are stored in two types of databases. PostgreSQL is used for data processing and long-term persistent storage, while Firebase Realtime Database is used for near real-time data synchronization with user interfaces, enabling timely updates for both the web and mobile applications.

#figure(
  image("figure-1.png"),
  caption: [
    Architecture of the IoT-based flood risk monitoring system, illustrating the sensor layer, edge processing using Raspberry Pi, MQTT communication, cloud-based flood risk analysis, data storage, and user interfaces for web and mobile platforms.
  ]
)

== 2.1. Hardware Design and Implementation
The hardware architecture of the proposed Flood Risk Monitoring System (FRMS) is designed to provide reliable real-time environmental monitoring using low-cost Internet of Things (IoT) components. As illustrated in Figure 1, the system consists of multiple environmental sensors connected to a Raspberry Pi–based edge device that performs local data processing and communication with the cloud infrastructure.
The monitoring station integrates several sensors to capture environmental conditions related to flood risk. These sensors include the JSN-SR04T ultrasonic sensor for water-level measurement, the MH-RD raindrop sensor module for rainfall detection, the DHT22 sensor for temperature and humidity monitoring, the BME280 environmental sensor for atmospheric pressure and environmental measurements, and the MQ-4 gas sensor for detecting methane concentrations in the surrounding environment. Together, these sensors provide comprehensive environmental data that can be used to assess potential flood conditions in the monitored area.
All sensors are connected to a Raspberry Pi device, which acts as the edge computing unit responsible for data acquisition, preprocessing, and communication with the cloud server. Node-RED is deployed on the Raspberry Pi to manage sensor data flows, perform initial rule-based processing, and display the current environmental status on a local LED display installed at the monitoring station. This local processing layer allows the system to provide immediate status monitoring and preliminary alerts at the device level.
After local processing, the Raspberry Pi transmits the collected sensor data through the Message Queuing Telemetry Transport (MQTT) protocol to the cloud infrastructure for further analysis and storage. MQTT is selected because of its lightweight design and efficiency for IoT environments with constrained bandwidth.
The physical hardware configuration of the monitoring station, including the Raspberry Pi and connected environmental sensors, is illustrated in <strong>Figure 2.</strong> The figure demonstrates the arrangement of the hardware components used for the prototype implementation of the flood monitoring station.

#figure(
  image("figure-2.png"),
  caption: [
  Physical prototype of the FRMS monitoring station showing the Raspberry Pi and the integrated environmental sensors used for multi-sensor data acquisition.
  ]
)

== 2.2. Real-Time Data Transmission and Storage
The FRMS uses a publish-subscribe communication model based on the Message Queuing Telemetry Transport (MQTT) protocol to deliver sensor data from the edge device to the cloud infrastructure in near real time. After local preprocessing on the Raspberry Pi, each monitoring station publishes JSON messages through topic structures such as `sensors/<device_id>/telemetry` for environmental measurements and `sensors/<device_id>/configure` for device registration and configuration updates. This topic separation allows the backend to distinguish between operational metadata and live sensor observations while keeping the communication layer lightweight and suitable for IoT deployments.

The telemetry payload contains the device identifier together with the environmental variables collected by the sensing unit, including BME280 and DHT22 temperature-humidity readings, atmospheric pressure, ultrasonic water-level measurement, rainfall detection status, and air-quality status. An optional timestamp can also be included in the payload. The configuration payload is used to transmit device status information, deployment coordinates, and metadata required by the alert mechanism, such as the water-level threshold, rain-detection enablement, and notification radius. When the cloud server receives these messages, it validates the payload structure before processing the data further.

The cloud listener is implemented in Golang and subscribes to the wildcard MQTT topic `sensors/+/+`, allowing a single service to receive messages from multiple monitoring stations. Incoming telemetry messages are decoded and associated with the corresponding registered device. If the edge device does not explicitly provide an alert severity value, the server derives it from the measured water level and the configured threshold of the device. Configuration messages are used to create new device records or update existing device information, including operating status, location, and device metadata. This approach supports centralized management of distributed monitoring stations without requiring complex communication logic on the edge device.

To support both long-term analysis and real-time visualization, the system adopts a dual-storage strategy. PostgreSQL stores persistent operational data, including registered devices, historical sensor readings, alerts, and emergency records. Each telemetry record is inserted into the `device_readings` table with timestamped values for temperature, humidity, air quality, pressure, water level, and rain detection status. In parallel, the latest device information and newest telemetry snapshot are synchronized to Firebase Realtime Database under paths such as `devices/<device_id>/info` and `devices/<device_id>/latest`. The web and mobile applications subscribe to these Firebase nodes to receive immediate updates without repeated polling, while REST-based backend services remain responsible for transactional data access and historical queries. As a result, the proposed transmission and storage pipeline provides both reliable archival storage and responsive real-time situational awareness for flood monitoring and emergency response.

= 3. Result
= 4. Discussion
= 5. Conclusion
