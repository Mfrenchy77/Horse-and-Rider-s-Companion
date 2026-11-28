# horseandriderscompanion

Welcome to Horse & Rider's Companion, the ultimate tool for the equestrian community. Our app offers a comprehensive platform that helps riders and horse enthusiasts of all levels enhance their skills and welfare of their horses through a suite of innovative features:
    Skill Tracking: Maintain a detailed log of your training sessions and achievements. Watch as you and your horse progress over time through clear, organized milestones.
    Curated Educational Resources: Dive into a diverse library of high-quality, community-rated educational content. From beginner tips to advanced techniques, there's something for everyone.
    Community Contributions: Engage with a vibrant community of equestrians. Share your insights, vote on content usefulness, and collaborate on training paths that benefit all users.
    Quality Assurance: Rely on a platform where content is constantly refined through community feedback and expert reviews to ensure the highest standards of reliability and relevance.

Whether you’re just starting out or are a seasoned rider, Horse & Rider's Companion is your go-to resource for training, learning, and connecting with fellow equestrians. Join our community today and take the first step towards a more informed and connected equestrian experience. Connect, learn, and grow with Horse & Rider's Companion — where every rider has a place.

## Web builds

Build the web app with WebAssembly support:

```sh
flutter build web --release --wasm --no-pub --dart-define-from-file=web_build_config.json
```

Flutter serves the Skwasm build to browsers that support WebAssembly GC and
WebGL, then selects the JavaScript/CanvasKit build for older browsers. The
Firebase Hosting workflows use this same dual-target build.
