import SwiftUI

struct ContentView: View {
    @State private var capturedImage: UIImage? = nil
    @State private var isShowingImagePicker = false
    @State private var isShowingSourceSelection = false
    @State private var selectedSourceType: UIImagePickerController.SourceType = .photoLibrary
    
    @State private var isUploading = false
    @State private var resultMessage = ""
    @State private var predictedLabel = ""
    @State private var confidence: Double = 0.0

    let apiURL = "https://recycle-backend-q17x.onrender.com/predict"

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                Text("Recycle Classifier")
                    .font(.largeTitle)
                    .fontWeight(.bold)

                if let image = capturedImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 300)
                        .cornerRadius(12)
                        .padding(.horizontal)
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 300)
                        .cornerRadius(12)
                        .overlay(Text("Tap below to select or take a photo"))
                        .padding(.horizontal)
                }

                Button("Select or Take Photo") {
                    isShowingSourceSelection = true
                }
                .padding()
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(10)
                .font(.headline)

                if capturedImage != nil {
                    Button(isUploading ? "Classifying..." : "Classify Image") {
                        uploadImage()
                    }
                    .padding()
                    .background(isUploading ? Color.gray : Color.green)
                    .foregroundColor(.white)
                    .cornerRadius(10)
                    .font(.headline)
                    .disabled(isUploading)
                }

                if !predictedLabel.isEmpty {
                    VStack(spacing: 10) {
                        Text("Prediction:")
                            .font(.title2)
                            .foregroundColor(.secondary)
                        
                        Text(predictedLabel.capitalized)
                            .font(.largeTitle)
                            .fontWeight(.bold)
                        
                        Text("Confidence: \(String(format: "%.1f", confidence * 100))%")
                            .font(.title3)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color(.systemGroupedBackground))
                    .cornerRadius(12)
                }

                Text(resultMessage)
                    .foregroundColor(.red)
                    .padding(.top)
            }
            .padding()
            .actionSheet(isPresented: $isShowingSourceSelection) {
                ActionSheet(title: Text("Choose Image Source"), buttons: [
                    .default(Text("Take Photo with Camera")) {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            selectedSourceType = .camera
                            isShowingImagePicker = true
                        } else {
                            resultMessage = "Camera not available on this device"
                        }
                    },
                    .default(Text("Choose from Photo Library")) {
                        selectedSourceType = .photoLibrary
                        isShowingImagePicker = true
                    },
                    .cancel()
                ])
            }
            .sheet(isPresented: $isShowingImagePicker) {
                ImagePicker(image: $capturedImage, sourceType: selectedSourceType)
            }
        }
    }

    func uploadImage() {
        guard let originalImage = capturedImage else {
            resultMessage = "No image selected"
            return
        }

        // Resize to 224x224 for ResNet18
        let resizedImage = resizeImage(image: originalImage, targetSize: CGSize(width: 224, height: 224))
        
        guard let imageData = resizedImage.jpegData(compressionQuality: 0.85) else {
            resultMessage = "Failed to compress image"
            return
        }

        isUploading = true
        resultMessage = "Sending to server..."
        predictedLabel = ""
        confidence = 0.0

        guard let url = URL(string: apiURL) else {
            resultMessage = "Invalid server URL"
            isUploading = false
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        let boundary = "Boundary-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()

        // Field name must be "file" to match your curl command
        body.append("--\(boundary)\r\n")
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"photo.jpg\"\r\n")
        body.append("Content-Type: image/jpeg\r\n\r\n")
        body.append(imageData)
        body.append("\r\n")
        body.append("--\(boundary)--\r\n")

        request.httpBody = body

        URLSession.shared.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                isUploading = false

                if let error = error {
                    resultMessage = "Upload failed: \(error.localizedDescription)"
                    return
                }

                guard let data = data,
                      let json = try? JSONDecoder().decode(PredictionResponse.self, from: data) else {
                    resultMessage = "Invalid response from server"
                    if let str = String(data: data ?? Data(), encoding: .utf8) {
                        print("Server response: \(str)")
                    }
                    return
                }

                predictedLabel = json.label
                confidence = json.confidence
                resultMessage = "Classification complete!"
            }
        }.resume()
    }

    // Resize while preserving aspect ratio
    func resizeImage(image: UIImage, targetSize: CGSize) -> UIImage {
        let size = image.size

        let widthRatio  = targetSize.width  / size.width
        let heightRatio = targetSize.height / size.height

        let ratio = min(widthRatio, heightRatio)
        let newSize = CGSize(width: size.width * ratio, height: size.height * ratio)

        UIGraphicsBeginImageContextWithOptions(newSize, false, 1.0)
        image.draw(in: CGRect(origin: .zero, size: newSize))
        let newImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()

        return newImage ?? image
    }
}

struct PredictionResponse: Codable {
    let label: String
    let confidence: Double
}

extension Data {
    mutating func append(_ string: String) {
        if let data = string.data(using: .utf8) {
            append(data)
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
