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

// -----------------------------------------------------------------------------
// 1. Introduction
// -----------------------------------------------------------------------------
= 1. Introduction

Floods are among the most devastating and frequently occurring natural disasters worldwide, resulting in significant economic losses, infrastructure damage, and human casualties. Consequently, effective flood risk monitoring and management are essential for improving disaster preparedness, enabling early warning systems, and supporting coordinated emergency responses. Recent advances in Internet of Things (IoT) technologies have enabled the deployment of decentralized environmental monitoring networks capable of collecting real-time data from flood-prone regions. IoT-based monitoring systems provide continuous environmental data streams, enhancing situational awareness and enabling faster response during flood events.

This study is the result of a collaborative initiative between Kasetsart University Sriracha Campus and Management and Science University to develop an IoT-Based Flood Risk Monitoring and Emergency Response System using multi-sensor integration and cloud computing, referred to as FRMS. The system focuses on integrating IoT sensing devices with user interfaces to support continuous flood monitoring and coordinated emergency management. The FRMS platform integrates multiple environmental sensors—including water level, rainfall detection, temperature, humidity, pressure, and air quality sensors—into a unified monitoring system designed for flood-prone areas. Sensor data are transmitted using the MQTT protocol, which provides efficient and reliable communication between edge devices and cloud-based infrastructure. Laboratory-based tests demonstrate that the system achieves near real-time performance, with an average latency of approximately two seconds from data acquisition to user interface display.

Despite advances in monitoring technologies, many communities—particularly in rural and flood-prone areas—still face significant challenges due to limited access to reliable flood monitoring information. Previous studies indicate that residents in such regions often experience reduced situational awareness and delayed response during flood events due to insufficient real-time data availability. In many cases, the lack of dependable monitoring infrastructure leads to disruptions in emergency response operations and disaster mitigation efforts. Furthermore, limited access to monitoring technologies has restricted community participation in water resource management and disaster preparedness initiatives. These challenges highlight the need for affordable and user-friendly monitoring systems that provide continuous real-time environmental information.

To address these challenges, recent research has explored the deployment of cost-effective IoT sensor networks for environmental monitoring in underserved regions. For example, ultrasonic sensors for water level measurement, combined with low-power microcontrollers and cellular connectivity such as portable 3G WiFi modules, have been proposed as practical solutions in areas lacking dedicated IoT networks such as LoRa. These systems enable continuous and high-frequency data collection, providing detailed location-specific environmental information. Such localized monitoring is particularly valuable for early flood detection and accurate flood assessment, especially in agricultural and aquaculture areas where satellite-based remote sensing may lack sufficient resolution.

Building upon these approaches, the proposed FRMS architecture integrates multi-sensor IoT devices with a cloud-based backend infrastructure to enable real-time monitoring and emergency coordination. The backend system utilizes Golang and PostgreSQL for data processing and storage, while Firebase Realtime Database supports instantaneous data synchronization with client applications. A TypeScript-based web platform and a Flutter-based mobile application provide data visualization dashboards, monitoring tools, and alert notifications for authorities and local communities. By combining continuous sensing, cloud computing, and multi-platform accessibility, the system aims to enhance community awareness and improve response coordination during flood emergencies.

Unlike previous studies that primarily focus on developing custom sensor hardware, this research emphasizes the integration of widely available, low-cost IoT sensors within a scalable monitoring and emergency response platform. The primary objective is to develop a reliable and accessible system that supports proactive flood management and encourages participation from local communities and volunteer organizations. Additionally, the system architecture is designed to support future extensions, including the integration of advanced analytical techniques such as computer vision and machine learning directly on Raspberry Pi devices to further enhance predictive accuracy and early warning capabilities.

// -----------------------------------------------------------------------------
// 2. Materials and Methods
// -----------------------------------------------------------------------------
= 2. Materials and Methods

To effectively monitor flood risk in flood-prone areas, this study integrates low-cost Internet of Things (IoT)-based environmental sensors. The proposed approach deploys sensors across multiple monitoring stations to collect comprehensive water-level and environmental data within the target area. The collected data are visualized through both mobile and web applications and processed using a rule-based alert mechanism. By combining sensor-based measurements with rule-based analysis implemented both locally on the Raspberry Pi device and on the cloud alert engine, the system provides a cost-effective and automated alternative to traditional flood monitoring methods.

The following sections describe the overall system architecture, the sensor deployment strategy, the interaction between software and hardware components, the data transmission mechanisms, and the visualization techniques used in this study. Figure 1 illustrates the overall architecture designed for this project. The IoT-based monitoring station consists of a Raspberry Pi integrated with multiple environmental sensors, including BME280 environmental sensor, DHT22 temperature and humidity sensor, JSN-SR04T ultrasonic water-level sensor, and the MH-RD raindrop sensor module. These sensors continuously collect environmental and water-level data from the surrounding environment. The Raspberry Pi processes the collected data locally and displays the current status on an LED display using Node-RED at the device level.

The collected sensor data are transmitted to a cloud server implemented in Golang. The server acts as a data listener, subscribing to specific MQTT topics in the format: `<broker_url>/<sensor_id>/{configure, telemetry}` using the Message Queuing Telemetry Transport (MQTT) protocol. The server also functions as an API interface and integrates external data sources, such as the OpenWeather API, to obtain precipitation data layers for map visualization and additional environmental information used in the weather dashboard. The cloud architecture processes the received sensor data to determine flood risk levels based on predefined thresholds. The processed data are stored in two database systems. PostgreSQL is used for data processing and long-term persistent storage, while Firebase Realtime Database is used for near real-time data synchronization with user interfaces, enabling timely updates for both web and mobile applications.

== 2.1 System Architecture

The proposed system follows a three-tier architecture: the Perception Layer, the Edge Layer, and the Cloud/Application Layer.

Perception Layer: Consists of heterogeneous hydrological and environmental sensors deployed at flood-prone monitoring sites.
Edge Layer: Centered around Raspberry Pi nodes, this layer performs local data formatting, basic thresholding, and protocol management (MQTT publishing).
Cloud/Application Layer: Managed by a Go 1.23 backend, this layer coordinates data storage (PostgreSQL/PostGIS), external API integration (OpenWeather), and service delivery to Flutter and React clients.

This distributed approach ensures that the system remains functional even when the connection to the central cloud is intermittently disrupted, with edge nodes capable of triggering local visual alarms.

#figure(
  image("figure-1-4.png", width: 70%),
  caption: [
    IoT-based flood risk monitoring architecture.
  ],
)

== 2.2 Hardware Implementation and Sensor Selection

The hardware architecture of the proposed Flood Risk Monitoring System (FRMS) is designed to provide reliable real-time environmental monitoring using low-cost Internet of Things (IoT) components. As illustrated in Figure 1, the system consists of multiple environmental sensors connected to a Raspberry Pi–based edge device that performs local data processing and communication with the cloud infrastructure.

The monitoring station integrates several sensors to capture environmental conditions related to flood risk. The sensing node is built around a Raspberry Pi edge computer, which serves as the central processing unit for the Perception Layer. It interfaces with the primary sensors through its GPIO and I2C ports:

JSN-SR04T (Ultrasonic): An industrial-grade, water-resistant ultrasonic sensor used to measure water level/depth. It calculates the distance to the water surface using ultrasonic time-of-flight, offering a range of up to 450 cm with high accuracy in outdoor environments.
MH-RD (Rain Sensor): This module detects the presence and intensity of precipitation by measuring resistance changes on a sensing pad. It provides early indications of rainfall before water levels begin to rise.
DHT22 and BME280: These sensors provide ambient temperature, humidity, and atmospheric pressure. The BME280, specifically, offers barometric altitude estimation, which is utilized to calibrate water level readings against local terrain elevation.

Together, these sensors provide comprehensive environmental data that can be used to assess potential flood conditions in the monitored area. All sensors are connected to a Raspberry Pi device, which acts as the edge computing unit responsible for data acquisition, preprocessing, and communication with the cloud server. Node-RED is deployed on the Raspberry Pi to manage sensor data flows, perform initial rule-based processing, and display the current environmental status on a local LED display installed at the monitoring station. This local processing layer allows the system to provide immediate status monitoring and preliminary alerts at the device level. After local processing, the Raspberry Pi transmits the collected sensor data through the Message Queuing Telemetry Transport (MQTT) protocol to the cloud infrastructure for further analysis and storage. MQTT is selected because of its lightweight design and efficiency for IoT environments with constrained bandwidth. The physical hardware configuration of the monitoring station, including the Raspberry Pi and connected environmental sensors, is illustrated in Figure 2. The figure demonstrates the arrangement of the hardware components used for the prototype implementation of the flood monitoring station.

#figure(
  image("figure-2.png", width: 90%),
  caption: [
    Physical prototype of the FRMS monitoring station showing the Raspberry Pi and the integrated environmental sensors used for multi-sensor data acquisition.
  ],
)

== 2.3. Real-Time Data Transmission and Storage

The FRMS uses a publish-subscribe communication model based on the Message Queuing Telemetry Transport (MQTT) protocol to deliver sensor data from the edge device to the cloud infrastructure in near real time. After local preprocessing on the Raspberry Pi, each monitoring station publishes JSON messages through topic structures such as

`sensors/<device_id>/telemetry` for environmental measurements

`sensors/<device_id>/configure` for device registration and configuration updates.

This topic separation allows the backend to distinguish between operational metadata and live sensor observations while keeping the communication layer lightweight and suitable for IoT deployments.

The telemetry payload contains the device identifier together with the environmental variables collected by the sensing unit, including BME280 and DHT22 temperature-humidity readings, atmospheric pressure, ultrasonic water-level measurement, rainfall detection status, and air-quality status. An optional timestamp can also be included in the payload. The configuration payload is used to transmit device status information, deployment coordinates, and metadata required by the alert mechanism, such as the water-level threshold, rain-detection enablement, and notification radius. When the cloud server receives these messages, it validates the payload structure before processing the data further.

The cloud listener is implemented in Golang and subscribes to the wildcard MQTT topic `sensors/+/+`, allowing a single service to receive messages from multiple monitoring stations. Incoming telemetry messages are decoded and associated with the corresponding registered device. If the edge device does not explicitly provide an alert severity value, the server derives it from the measured water level and the configured threshold of the device. Configuration messages are used to create new device records or update existing device information, including operating status, location, and device metadata. This approach supports centralized management of distributed monitoring stations without requiring complex communication logic on the edge device.

To support both long-term analysis and real-time visualization, the system adopts a dual-storage strategy. PostgreSQL stores persistent operational data, including registered devices, historical sensor readings, alerts, and emergency records. Each telemetry record is inserted into the `device_readings` table with timestamped values for temperature, humidity, air quality, pressure, water level, and rain detection status. In parallel, the latest device information and newest telemetry snapshot are synchronized to Firebase Realtime Database under paths such as `devices/<device_id>/info` and `devices/<device_id>/latest`.

The web and mobile applications subscribe to these Firebase nodes to receive immediate updates without repeated polling, while REST-based backend services remain responsible for transactional data access and historical queries. As a result, the proposed transmission and storage pipeline provides both reliable archival storage and responsive real-time situational awareness for flood monitoring and emergency response.

#figure(
  image("figure-3.png", width: 90%),
  caption: [
    Real-time data transmission and storage workflow of FRMS.
  ],
)

== 2.4 Server-Side Architecture (Go Backend)

The cloud backend is developed in Go and exposes authenticated REST endpoints for emergency management, authority/team administration, user settings, notification delivery, and device/alert access. The service integrates PostgreSQL/PostGIS for persistent and geospatial data, Firebase Realtime Database for low-latency synchronization, Firebase Cloud Messaging for push delivery, and MQTT ingestion for sensor-originated events.

=== 2.4.1 Emergency Management Lifecycle

The emergency workflow is implemented as a backend state machine with role-restricted transitions. The primary progression is `pending -> accepted -> assigned -> dispatched -> resolved`, with `expired` and `cancelled` as terminal outcomes. The workflow is initiated by authenticated users through `/api/v1/emergency/trigger`, where the server validates that no other active emergency exists for the same requester in the active window before creating a new `pending` case.

On creation, the backend persists the incident in PostgreSQL/PostGIS, records geospatial coordinates, links an emergency alert, and synchronizes the incident node to Firebase Realtime Database. This implementation preserves transactional consistency in PostgreSQL while enabling near real-time UI updates through Firebase subscriptions.

Authority-side handling is performed by responder-admin users. Acceptance is executed through `/api/v1/emergency/{emergency_id}/accept` (on behalf of an authority), followed by team assignment through `/api/v1/emergency/{emergency_id}/assign`. The first assignment transitions the case from `accepted` to `assigned`; subsequent assignments may append additional teams to support multi-team operations.

At responder level, team leads process assignments via `/team-accept` and `/team-reject`. The first accepted team transitions the emergency to `dispatched`; rejected assignments are retained in the team-assignment history and do not invalidate the incident. Resolution is finalized through `/resolve`, with optional resolution notes recorded for operational traceability.

Two operational recovery paths are implemented. First, authority acceptance can be withdrawn through `/cancel-acceptance`, which returns the emergency from `accepted` to `pending` for reassignment. Second, a background expiry worker marks stale `pending` cases as `expired` according to server policy. User-initiated cancellation (`/api/v1/emergency/cancel`) is restricted to `pending` emergencies.

For auditability, all major transitions are written as immutable records in `emergency_events` with actor, event type, old/new status, and metadata. This event log supports timeline reconstruction, accountability, and post-incident analysis.

=== 2.4.2 Role-Based Access Control (RBAC)

The FRMS backend applies a hierarchical Role-Based Access Control (RBAC) model to ensure that each actor can only perform operations that match operational responsibility. Four roles are defined in the production workflow: `user`, `responder`, `responder admin`, and `admin`. Authorization is enforced through token-verified middleware and endpoint-level policy checks in the Go service, and the same restrictions are reflected in mobile and web interfaces to maintain consistent behavior across clients.

In this model, `user` represents authenticated civilians or field users who can submit emergency requests, monitor authorized alerts, and cancel only their own requests while still in the `pending` state. `responder` represents operational team leads who act on assignments issued by command units, including accepting or rejecting team assignments and resolving dispatched incidents. `responder admin` represents command/authority operators responsible for incident intake and coordination, including authority-side acceptance and team assignment. `admin` is reserved for platform governance tasks such as authority management and role administration, and does not directly execute incident lifecycle transitions in routine operations.

#set text(size: 7pt)
#table(
  columns: (3fr, 1fr, 1fr, 1fr, 1fr),
  align: (left, center, center, center, center),
  stroke: 0.5pt,
  inset: 6pt,
  table.header(
    [*Permission Scope*], [*User*], [*Responder*], [*Responder Admin*], [*Admin*],
  ),
  [View station information and latest telemetry], [✓], [✓], [✓], [✓],
  [View nearby alerts and emergency feed], [✓], [✓], [✓], [✓],
  [Trigger emergency request], [✓], [✓], [✓], [✓],
  [Operate emergency status transitions], [[1]], [[4,5]], [[2,3]], [✗],
  [Manage responder teams], [✗], [✗], [✓], [✓],
  [Manage authority entities], [✗], [✗], [✗], [✓],
  [Manage role assignment and promotion], [✗], [✗], [✗], [✓],
)
#set text(size: 9pt)

=== *Transition definitions used in the RBAC matrix (1–5).*

[1] `pending -> cancelled`: requester cancels own emergency before authority acceptance.
[2] `pending -> accepted`: authority-side acceptance by `responder admin`.
[3] `accepted -> assigned`: one or more teams assigned by `responder admin`.
[4] `assigned -> dispatched`: assigned team lead (`responder`) accepts mission.
[5] `dispatched -> resolved`: assigned team lead (`responder`) closes incident with resolution confirmation.

== 2.5 Mobile Application Implementation (Flutter)

The mobile client is implemented in Flutter and uses Firebase Authentication for identity, Dio-based API communication, Riverpod for state management, and Firebase Realtime Database streams for live incident updates. The app also integrates Firebase Cloud Messaging for push delivery and Mapbox-based mapping for spatial situational awareness.

#figure(
  image("figure-4.png", width: 90%),
  caption: [
    Mobile emergency flow (request submission, active incident tracking).
  ],
)

#figure(
  image("figure-5.png", width: 90%),
  caption: [
    Mobile emergency flow (active incident tracking, team-lead accept/reject, and resolution screen).
  ],
)

In operational flow, users can submit emergency requests, monitor active incidents, and cancel only `pending` requests. For responder roles, emergency inbox and map layers are filtered by role and team assignment logic, with team leads able to accept/reject assignments and complete resolution actions. Notification-driven navigation is supported through foreground/background handlers, enabling direct transition to incident views when assignment or alert events are received.

== 2.6 Web Management Interface (React)

The web management interface is built with React, TanStack Query, and Firebase integration for synchronized emergency views. Route-level access control is enforced by role (`responder`, `responder admin`, `admin`) and aligns with backend policy.

#figure(
  image("figure-6.png", width: 90%),
  caption: [
    Web command interface for emergency operations (acceptance, team assignment, lifecycle timeline, and authority/team administration).
  ],
)

Operationally, the emergency detail workflow follows the same server lifecycle (`pending -> accepted -> assigned -> dispatched -> resolved`). Responder-admin users can accept incidents for authorities, assign one or more teams, and cancel authority acceptance when reassignment is needed. Team-lead responders can accept/reject assignment and resolve incidents. The dashboard and detail pages visualize current state, assignment status, and event timelines, while admin modules provide authority and role management functions.

// -----------------------------------------------------------------------------
// 3. Results and Discussion
// -----------------------------------------------------------------------------
= 3. Results and Discussion

TODO: should report quantitative and operational outcomes of the implemented FRMS platform

#figure(
  rect(
    width: 100%,
    height: 7cm,
    stroke: 1pt + gray,
    fill: luma(245),
  ),
  caption: [
    *Figure Placeholder (R1).* End-to-end latency distribution (sensor/event generation to client update), including median, interquartile range, and tail behavior under different network conditions.
  ],
)

#figure(
  rect(
    width: 100%,
    height: 7cm,
    stroke: 1pt + gray,
    fill: luma(245),
  ),
  caption: [
    *Figure Placeholder (R2).* Emergency lifecycle performance metrics (time-to-accept, time-to-assign, time-to-dispatch, and time-to-resolve), summarized across representative incident scenarios.
  ],
)

#figure(
  rect(
    width: 100%,
    height: 7cm,
    stroke: 1pt + gray,
    fill: luma(245),
  ),
  caption: [
    *Figure Placeholder (R3).* Role-based operational dashboard snapshot comparing incident loads and status counts (`pending`, `accepted`, `assigned`, `dispatched`, `resolved`, `expired`) over a selected study period.
  ],
)

// -----------------------------------------------------------------------------
// 4. Conclusion and Future Work
// -----------------------------------------------------------------------------
= 4. Conclusion and Future Work

This study presents an integrated IoT-based flood monitoring and emergency response framework that combines multi-sensor field acquisition, MQTT/cloud ingestion, dual-database synchronization, and role-governed emergency operations. Based on the implemented codebase, the system supports a complete operational chain from citizen-triggered requests to authority acceptance, team assignment, dispatch, and final resolution with auditable event logging. The architecture demonstrates how PostgreSQL/PostGIS and Firebase Realtime Database can be combined to provide both reliable persistence and responsive client synchronization for time-critical emergency coordination.

The current implementation also establishes a practical governance model through hierarchical RBAC (`user`, `responder`, `responder admin`, `admin`) and aligns mobile/web behavior with backend transition constraints. This improves operational clarity and reduces ambiguity during multi-team incident response, especially in distributed flood scenarios.

Future work will focus on quantitative evaluation in Section 3 (latency, assignment-to-dispatch time, and notification effectiveness), wider field deployment under diverse network conditions, and progressive edge intelligence integration (e.g., vision-assisted scene understanding). Additional communication resilience options, including long-range networking, can further strengthen performance in low-connectivity flood-prone regions.
