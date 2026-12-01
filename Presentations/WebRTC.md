## Behind the Scenes of Real-Time Video Calling

A video call may look simple from a user's perspective. We select a contact, press the call button, and start talking.
However, behind this simple experience, several technical challenges must be solved.
Two devices need to find each other, establish a connection, exchange audio and video in real time, maintain connection stability, and protect the communication.

## A Simple Scenario

Imagine two users:

- **Alice:** Using a smartphone with a 4G/5G mobile connection.
- **Bob:** Using an Android smartphone connected to the company's Wi-Fi.

Alice starts a video call, and Bob accepts it.

Both users can now see and hear each other. Everything seems straightforward, but several things must happen behind the scenes to make this possible.

## Main Engineering Challenges

### 1. User Discovery and Call Coordination

The application needs to identify the recipient, notify them about the incoming call, and exchange the information required to start the communication.

### 2. Network Connectivity

Alice and Bob are connected to different networks. Their devices may not be able to communicate directly.

The system needs a way to establish a connection between devices across different networks.

### 3. Real-Time Media Transmission

Audio and video must be captured, prepared, transmitted, and played on the receiving device.

This process must happen with minimal delay to provide a natural conversation experience.

### 4. Connection Stability

Network conditions can change during a call.

For example, Alice may switch from Wi-Fi to mobile data, or one user's internet connection may become unstable.

The system should adapt to these changes and keep the call running whenever possible.

### 5. Security

<br/>

## What is WebRTC?

Audio, video, and conversation data must be protected during communication.

The system must ensure that unauthorized parties cannot access the communication.

WebRTC stands for Web Real-Time Communication. It is an open technology that enables real-time communication between devices, allowing applications to exchange audio, video, and arbitrary data.

Its primary goal is to make real-time communication possible with low latency, without requiring users to install additional plugins or software in supported environments.

WebRTC is not a single protocol or a ready-to-use video calling service. It is a collection of standards, protocols, and APIs that work together to establish and maintain real-time communication.

### 1. What Problems Does WebRTC Solve?
Before WebRTC, implementing real-time audio and video communication across different browsers and devices required significant effort.

Developers had to deal with several challenges:
- Capturing audio and video from devices.
- Establishing connections between devices.
- Handling different network conditions.
- Transmitting media with low latency.
- Managing encryption and communication security.
WebRTC provides standardized building blocks for these tasks, allowing developers to focus more on application logic instead of implementing the entire communication infrastructure from scratch.

### 2. How Is WebRTC Different from HTTP and WebSocket?
HTTP, WebSocket, and WebRTC are designed for different communication needs.

#### HTTP

HTTP follows a request-response model. A client sends a request to a server, and the server returns a response.

It is commonly used for loading web pages, calling APIs, and transferring resources.

#### WebSocket

WebSocket provides a persistent, bidirectional connection between a client and a server.

Both sides can send messages independently without establishing a new connection for every message.

It is commonly used for chat applications, notifications, and real-time application updates.

#### WebRTC

WebRTC is designed for real-time communication between devices, especially for audio and video transmission.

Unlike HTTP and WebSocket, its media communication is typically established directly between peers when network conditions allow it. If a direct connection is not possible, media can be relayed through a server.
Technology	Communication Model	Common Use Case
HTTP	Request / Response	REST APIs, web content
WebSocket	Bidirectional client-server	Chat, notifications
WebRTC	Real-time peer-to-peer or relayed communication	Audio and video calls

### 3. Is WebRTC Only for Browsers?
No. Although WebRTC was initially developed to enable real-time communication in web browsers, it is also available for native mobile and desktop applications.

For example:
- Web: JavaScript WebRTC APIs in supported browsers.
- iOS: Native WebRTC libraries can be integrated into Swift applications.
- Android: WebRTC libraries can be integrated into native Android applications.
This means Alice can use a native iOS application while Bob uses an Android application, and both can communicate using WebRTC.

### 4. What WebRTC Does Not Provide
One important point is that WebRTC does not provide everything required to build a complete video calling application.

For example, WebRTC does not define or provide an application-level signaling server.

The application needs its own signaling mechanism to:
- Identify users and initiate calls.
- Notify the recipient about incoming calls.
- Exchange the information required to establish a connection.
- Coordinate connection setup between peers.
This is typically implemented using technologies such as WebSocket or HTTP.

<br/>

## High-Level Architecture of WebRTC

A WebRTC application consists of several components that work together to establish and maintain a real-time communication session.

Although WebRTC handles media communication, a complete video calling application requires additional components for user management, call coordination, and network connectivity.

Let's look at the main components involved in a typical WebRTC video call.

### 1. Client Application
The client application is the application used by each participant.

It is responsible for:
- User authentication and identification.
- Starting and receiving calls.
- Requesting camera and microphone permissions.
- Managing the user interface.
- Handling call states, such as connecting, connected, and disconnected.
In our scenario, Alice uses an iOS application, while Bob uses an Android application.

Both applications use WebRTC capabilities to establish a communication session.

#### 2. Media Capture
Before sending audio and video, each device needs to capture media from its camera and microphone.

The Media Capture component is responsible for:
- Accessing the camera and microphone.
- Capturing audio and video.
- Creating media streams.
- Preparing media tracks for transmission.
For example, Alice's application captures video from her front camera and audio from her microphone.

The same process happens on Bob's device.

### 3. RTCPeerConnection
RTCPeerConnection is the central component of WebRTC.

It manages the connection between two peers and coordinates the processes required for media communication.

Its responsibilities include:
- Managing connection establishment.
- Negotiating media capabilities.
- Handling network connectivity.
- Sending and receiving audio and video.
- Managing connection state.
Both Alice and Bob have their own RTCPeerConnection instance.

These instances work together to establish the communication session.

### 4. Signaling Server
Before two devices can establish a WebRTC connection, they need to exchange some information.

This is where the Signaling Server comes in.

It is responsible for coordinating the initial communication between participants.

Typical responsibilities include:
- Notifying Bob about Alice's incoming call.
- Exchanging connection negotiation information.
- Exchanging network candidate information.
- Managing call-related events.
The signaling server does not normally carry the actual audio and video streams.

It only helps the two peers exchange the information required to establish their connection.

The signaling mechanism is implemented by the application and can use technologies such as WebSocket.

### 5. STUN and TURN Servers
In real-world networks, devices are often behind routers, NAT, or firewalls.

As a result, two devices may not be able to communicate directly without additional network assistance.

WebRTC uses STUN and TURN servers to help establish connectivity.

STUN Server

A STUN server helps a device discover how it is seen from the public network.

This information can help peers establish a direct connection.

TURN Server

If a direct connection cannot be established, a TURN server can relay audio, video, and data between the peers.

We will explore how these servers work and how WebRTC selects a working network path in the NAT Traversal section.

### 6. Media Transport
Once a connection is established, audio and video need to be transmitted between the devices.

The Media Transport component handles the delivery of real-time media.

Its responsibilities include:
- Transmitting audio and video packets.
- Handling packet delivery and timing.
- Supporting media synchronization.
- Working with network conditions to maintain communication quality.
Whenever possible, media is transmitted directly between Alice and Bob.

If a direct connection is not possible, media can travel through a TURN relay server.
7. How Do These Components Work Together?
Let's follow Alice and Bob through a typical video call.
1. Alice opens the application and starts a video call with Bob.
2. The client application sends a call invitation through the signaling server.
3. Bob receives the incoming call and accepts it.
4. Both applications access their cameras and microphones.
5. Alice and Bob exchange the information required to negotiate their WebRTC connection through the signaling server.
6. Their WebRTC components attempt to establish a working network connection, using STUN and, if necessary, TURN.
7. Once the connection is established, audio and video start flowing between the devices.
At this point, both users can see and hear each other.

The important thing to understand is that signaling and media transport are two separate responsibilities:
- Signaling coordinates the connection setup.
- Media Transport carries the actual audio and video.
This separation is a fundamental part of WebRTC architecture.

<br/>

### Media Capture & Processing

Before audio and video can be transmitted through WebRTC, they must first be captured from the user's device and prepared for transmission.

This process involves accessing the camera and microphone, managing media streams, applying audio and video processing, and configuring media quality.

### Let's see how this works in a typical video call.

1. Accessing the Camera and Microphone
The first step is to obtain access to the device's camera and microphone.

The application must request permission from the user before accessing these devices.

In web applications, WebRTC provides the getUserMedia() API for this purpose.

For example, Alice's application requests access to her front camera and microphone when she starts a video call.

In native mobile applications, similar functionality is provided by platform-specific frameworks:
- iOS: AVFoundation.
- Android: CameraX and Android audio APIs.
Although the implementation differs between platforms, the overall goal is the same: capture audio and video from the device.

2. MediaStream and MediaStreamTrack
WebRTC represents captured media using two important concepts: MediaStream and MediaStreamTrack.

### MediaStream

A MediaStream is a collection of media tracks that belong together.

For example, a video call may use one MediaStream containing:
- One audio track from the microphone.
- One video track from the camera.
MediaStreamTrack

A MediaStreamTrack represents a single media source, such as audio or video.

Each track can be managed independently.

For example:
- Alice can mute her microphone by disabling the audio track.
- She can turn off her camera by disabling the video track.
- She can replace or switch the video source when changing cameras.
This separation makes media management more flexible.

3. Audio and Video Processing
Raw audio and video captured from a device are not always ready for transmission.

They may require processing to improve quality and provide a better user experience.

### Audio Processing

Common audio processing features include:
- Echo Cancellation: Reduces the echo created when speaker output is captured again by the microphone.
- Noise Suppression: Reduces unwanted background noise.
- Automatic Gain Control (AGC): Automatically adjusts microphone volume to maintain a more consistent audio level.
These features help users hear each other more clearly, especially when using phone speakers or making calls in noisy environments.

Video Processing

Video processing may include:
- Resizing video frames to the required resolution.
- Adjusting frame rate.
- Applying orientation and camera transformations.
- Preparing frames for video encoding.
For example, an application may reduce video resolution or frame rate when network conditions or device performance are limited.
4. Video Resolution, Frame Rate, and Bitrate
Video quality is influenced by several important parameters.

Resolution

Resolution determines the number of pixels in each video frame.

Common examples include:
- 640 × 480 (480p)
- 1280 × 720 (720p)
- 1920 × 1080 (1080p)
Higher resolution generally provides more visual detail but requires more processing power and network bandwidth.

Frame Rate (FPS)

Frame rate represents the number of video frames captured or displayed per second.

For example:
- 15 FPS: Lower frame rate, potentially less smooth.
- 30 FPS: Common for video calling.
- 60 FPS: Smoother motion, but requires more resources.
Bitrate

Bitrate represents the amount of data used to encode and transmit media per second.

It is usually measured in Kbps or Mbps.

A higher bitrate can improve quality, but it also requires more network bandwidth.

These parameters are closely related. Increasing resolution or frame rate generally increases the amount of data that needs to be processed and transmitted.
5. Media Constraints and Device Selection
Applications often need to control how media is captured.

For example, a video calling application may request:
- A specific camera, such as the front-facing camera.
- A preferred video resolution.
- A target frame rate.
- Audio processing options.
In browser-based WebRTC applications, these requirements can be specified using media constraints with getUserMedia().

The application can also allow users to switch between available cameras or select a different microphone.

However, requested settings are not always guaranteed. The actual result depends on device capabilities, browser support, and operating system limitations.
6. What Happens Before Media Is Sent?
Let's return to Alice and Bob.

When Alice starts a video call:
1. The application requests camera and microphone permissions.
2. The camera captures video frames.
3. The microphone captures audio samples.
4. The application creates audio and video tracks.
5. Audio and video processing is applied where supported.
6. The captured media is provided to the WebRTC connection.
7. WebRTC prepares the media for transmission, including encoding it into suitable formats.
The same process happens on Bob's device.

At this stage, both devices have captured and prepared their media. The next step is to establish the connection and negotiate how this media will be exchanged.

We will explore that process in the Signaling, SDP, and Offer/Answer section.

<br/>

### Signaling, SDP & Connection Establishment
Before two devices can communicate through WebRTC, they need to exchange information and agree on how the communication will work.

This process is called Signaling.
1. Signaling
Signaling is responsible for exchanging the information required to establish a WebRTC connection.

It is not provided by WebRTC itself. Each application implements its own signaling mechanism, commonly using WebSocket or HTTP.

The signaling channel is used to:
- Initiate and coordinate calls.
- Exchange session descriptions.
- Exchange ICE candidates.
The signaling server coordinates the connection setup but does not normally carry the actual audio and video.
2. SDP and Offer/Answer
SDP (Session Description Protocol) describes the media capabilities and configuration of a communication session.

It includes information such as supported audio and video formats, media settings, and connection parameters.

WebRTC uses an Offer/Answer process:
1. Alice creates an SDP Offer.
2. Alice sends it to Bob through the signaling channel.
3. Bob processes the Offer and creates an SDP Answer.
4. Bob sends the Answer back to Alice.
5. Both peers apply the received descriptions to their connections.
This allows both devices to agree on a compatible media configuration.
3. ICE Candidate Exchange
Exchanging SDP is not enough to establish connectivity.

Each peer also needs to discover possible network paths and exchange this information through signaling. These network options are called ICE Candidates.

WebRTC uses these candidates to check which network path can successfully connect the two peers.

With Trickle ICE, candidates can be exchanged as soon as they become available instead of waiting for the entire gathering process to finish.

We will explore how ICE works and how STUN and TURN help establish connectivity in the next section.
4. Complete Connection Setup
In our scenario:
1. Alice starts a call with Bob.
2. Alice sends an SDP Offer through the signaling server.
3. Bob accepts the call and returns an SDP Answer.
4. Both peers exchange ICE Candidates.
5. WebRTC checks possible network paths.
6. Once a working connection is established, media transmission can begin.
The important distinction is:
- Signaling: Exchanges connection information.
- SDP: Describes the communication session.
- Offer/Answer: Negotiates compatible settings.
- ICE: Finds a working network path.

<br/>

### NAT Traversal – STUN, TURN & ICE
In real-world networks, devices are usually behind routers, NAT, or firewalls. This makes direct communication between two devices challenging.

WebRTC uses three important mechanisms to establish connectivity: STUN, TURN, and ICE.
1. What Is NAT?
NAT (Network Address Translation) allows multiple devices in a private network to share a public IP address.

For example:
- Alice is connected to a mobile network.
- Bob is connected to the company's Wi-Fi.
- Both devices have private network addresses.
- Their public network addresses may be different from their local addresses.
Because of NAT and firewall rules, devices cannot always receive incoming connections directly.
2. STUN Server
STUN (Session Traversal Utilities for NAT) helps a device discover its public-facing IP address and port as observed by an external server.

This information can be used to discover a possible direct connection path between peers.

For example, Alice contacts a STUN server to discover how her device appears from the public network.

STUN helps discover connectivity information, but it does not guarantee that a direct connection will succeed.
3. TURN Server
Sometimes, network restrictions prevent two devices from establishing a direct connection.

In this situation, WebRTC can use a TURN (Traversal Using Relays around NAT) server.

Instead of communicating directly, both peers send their media through the TURN server, which relays it to the other peer.

This makes communication possible even in restrictive network environments, but it introduces additional bandwidth usage and infrastructure costs.
4. ICE – Finding the Best Connection Path
ICE (Interactive Connectivity Establishment) coordinates the process of finding a working network path between two peers.

It gathers and checks different connection options, including:
- Host Candidate: A local network address.
- Server Reflexive Candidate: A public-facing address discovered through STUN.
- Relay Candidate: An address provided by a TURN server.
ICE performs connectivity checks to determine which candidate pair can successfully communicate.

If a direct path works, WebRTC can use it. Otherwise, it can use a TURN relay.
5. Putting It All Together
When Alice and Bob start a call:
1. Both devices gather available ICE Candidates.
2. STUN helps discover their public-facing addresses.
3. They exchange candidates through the signaling server.
4. ICE checks possible connection paths.
5. If a direct connection works, media flows between the peers.
6. If direct communication fails, TURN relays the media.
This process is called NAT Traversal.

The main goal is to establish a working connection despite different network configurations and restrictions.

<br/>

### This is where RTP, RTCP, and Codecs come into play.
1. RTP – Real-time Transport Protocol
RTP is responsible for carrying real-time audio and video packets between participants.

It includes information such as:
- Sequence Number: Helps identify packet order and detect missing packets.
- Timestamp: Helps maintain the correct playback timing.
RTP handles media transport, but it does not guarantee that every packet will arrive.
2. RTCP – RTP Control Protocol
RTCP works alongside RTP and provides feedback about media quality.

It helps monitor:
- Packet loss
- Jitter
- Round-trip time (RTT)
WebRTC can use this feedback to adapt media quality, for example by reducing video bitrate when network conditions become poor.
3. Codecs – Encoding and Decoding
Before transmission, raw audio and video must be compressed. This is the job of codecs.

Common WebRTC codecs include:
- Opus: Widely used for audio.
- VP8: A common video codec.
- H.264: Another widely supported video codec.
The sender encodes media, and the receiver decodes it for playback.
4. Handling Network Conditions
Real-time communication is sensitive to network quality.

WebRTC uses techniques such as:
- Jitter Buffer: Helps smooth playback when packets arrive at irregular intervals.
- Bitrate Adaptation: Adjusts media quality based on available bandwidth.
- Packet Loss Handling: Uses feedback and recovery mechanisms to reduce the impact of lost packets.
Media is commonly protected using SRTP (Secure RTP), which encrypts and authenticates RTP packets. We will cover security in the next section.

<br/>

### WebRTC Security

1. Media Encryption: DTLS-SRTP
WebRTC uses encryption to protect audio and video during transmission.

Two important technologies are involved:
- DTLS (Datagram Transport Layer Security): Establishes encryption keys between endpoints through a handshake.
- SRTP (Secure Real-time Transport Protocol): Uses those keys to encrypt and authenticate audio and video packets.
In simple terms, DTLS helps establish the security keys, while SRTP protects the media packets.
2. Signaling Security
WebRTC does not define its own signaling mechanism. Applications usually implement signaling using WebSocket or HTTP.

Therefore, signaling must also be secured:
- Use HTTPS or WSS to protect signaling traffic.
- Authenticate users before allowing them to join calls.
- Verify that users are authorized to access a session.
3. Encryption vs. End-to-End Encryption
An important distinction:

Encrypted media transport does not always mean true End-to-End Encryption (E2EE).

In a direct peer-to-peer connection, media is generally encrypted between the two endpoints.

However, in group calls using an SFU server, each participant may have an encrypted connection to the server. Depending on the architecture, the server may be able to access the media.

Additional E2EE mechanisms are needed when the server must not be able to access media content.

<br/>

### Real-World Challenges & Group Calls

So far, we have explored how WebRTC establishes connections and transfers media. However, real-world video calling introduces additional challenges, especially when network conditions change or multiple participants join a call.
1. Real-World Network Challenges
In real applications, network conditions are not always stable.

Some common challenges include:
- Network Switching: Alice may switch from Wi-Fi to mobile data during a call.
- NAT and Firewall Restrictions: Some networks restrict UDP traffic or prevent direct peer-to-peer connections.
- Packet Loss and Jitter: Network instability can reduce audio and video quality.
- Bandwidth Limitations: WebRTC may need to reduce video resolution or bitrate to maintain a stable call.
WebRTC can monitor connection quality, adapt media bitrate, and use mechanisms such as ICE Restart to recover connectivity when network conditions change.
2. Group Calls: Different Architectures
When more than two participants join a call, the system needs a scalable way to distribute media.

There are three common architectures:

Mesh (Peer-to-Peer)

Each participant sends media directly to every other participant.
- No media server is required.
- Network usage increases significantly as participants increase.
- Suitable mainly for small groups.
SFU (Selective Forwarding Unit)

Each participant sends their media to an SFU server, which forwards selected streams to other participants.
- Reduces the upload bandwidth required from each client.
- Scales better than Mesh.
- Commonly used in modern video-conferencing systems.
MCU (Multipoint Control Unit)

The MCU receives media from participants, decodes it, combines audio/video streams, and sends the result back.
- Centralizes media processing.
- Requires more server resources.
- Can introduce additional processing latency.
3. Comparing Group Call Architectures
Architecture	Media Processing	Scalability
Mesh	Direct peer-to-peer	Low
SFU	Forwards selected streams	High
MCU	Mixes and combines streams	High, but resource-intensive

### End-to-End Call Flow & Wrap-up

Now let's put everything together and follow the complete lifecycle of a WebRTC video call between Alice and Bob.

1. Complete Call Flow
Imagine Alice starts a video call with Bob.

The process follows these steps:
1. Call Initiation: Alice starts a call, and the application notifies Bob through the Signaling Server.
2. Media Capture: Both applications access their cameras and microphones.
3. SDP Negotiation: Alice creates an SDP Offer and sends it to Bob. Bob responds with an SDP Answer.
4. ICE Candidate Exchange: Both sides gather and exchange network candidates through Signaling.
5. NAT Traversal: STUN helps discover public-facing addresses, while TURN provides a relay when a direct connection is not possible.
6. Connection Establishment: ICE performs connectivity checks and selects a suitable network path.
7. Secure Connection: DTLS establishes security keys, and SRTP protects media packets.
8. Media Transmission: RTP carries audio and video, while RTCP provides feedback about connection quality.
9. Call Adaptation: WebRTC adjusts media quality according to network conditions.
10. Call Termination: When either participant ends the call, the application closes the connection and releases media resources.
2. What Happens If Alice Changes Networks?
Imagine Alice switches from Wi-Fi to mobile data during the call.

The existing network path may no longer work.

WebRTC can detect connectivity problems and attempt to recover the connection, for example by performing an ICE Restart.

During recovery, media quality may temporarily decrease or the call may briefly freeze.

This is why connection monitoring and recovery mechanisms are important in real-world applications.
3. Final Architecture Overview
The complete WebRTC process can be summarized as follows:
Alice – iOS App

Camera & Microphone

Signaling: SDP & ICE Candidates

Signaling Server

Call coordination – Not media transport


Bob – Android App

Camera & Microphone


Media Connection
ICE → DTLS-SRTP → RTP / RTCP

Connectivity → Security → Media Transport

STUN and TURN assist ICE in finding a working network path.

4. Final Takeaways
WebRTC is not a single protocol. It is a collection of APIs, protocols, and mechanisms working together to enable real-time communication.

The key concepts we covered are:
- Signaling: Coordinates call setup and exchanges connection information.
- SDP: Describes media capabilities and session parameters.
- ICE, STUN & TURN: Establish a working network path.
- RTP & RTCP: Handle media transport and quality feedback.
- DTLS-SRTP: Protect media transmission.
- SFU & MCU: Help distribute media in group calls.
The next time you make a video call, remember that many different technologies are working together behind that simple Call button.