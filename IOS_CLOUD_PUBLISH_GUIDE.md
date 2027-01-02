# Silver Ray Realty iOS — Cloud Build & App Store Connect Guide (No Mac Required)

- **Bundle Identifier / SKU:** `com.silverray.crm`
- **App Store Connect Apple ID:** `6838765459`
- **Firebase Project / Database:** `silverrayrealtyweb` / `silverraycrm` (`asia-south1`)
- **CI Workflow:** `silverray-ios-appstore` in `/codemagic.yaml`

---

## 1. Download Firebase iOS Config (`GoogleService-Info.plist`)
1. Open **Firebase Console** -> Project `silverrayrealtyweb` -> **Project Settings** -> **Add app** -> **iOS**.
2. Enter Apple bundle ID: `com.silverray.crm` and App Store ID: `6838765459`.
3. Download `GoogleService-Info.plist`.
4. Base64-encode it (using PowerShell `[Convert]::ToBase64String([IO.File]::ReadAllBytes("GoogleService-Info.plist"))` on Windows or any base64 tool) so you can paste it into Codemagic cleanly without committing secrets.

## 2. Connect App Store Connect API Key in Codemagic
1. Push this repository to GitHub (via AI Studio **Push to GitHub**).
2. Log in to **Codemagic** (`codemagic.io`) and add the repository.
3. In **App Store Connect** -> **Users and Access** -> **Integrations** -> **App Store Connect API**, generate a key with **Admin** access (required if Codemagic creates an Apple Distribution certificate automatically, or use **App Manager** and add `CERTIFICATE_PRIVATE_KEY`) and download the `.p8` file.
4. In Codemagic **Team / User Settings -> Integrations -> App Store Connect**, upload the `.p8` key, Issuer ID, and Key ID, naming the integration **`Silver Ray Realty`** (matching `codemagic.yaml`).

## 3. Add Codemagic Environment Group (`firebase_ios`)
In Codemagic **App Settings -> Environment variables**, create group `firebase_ios` containing:
- `GOOGLE_SERVICE_INFO_PLIST` *(Secure)*: Base64 contents of your `GoogleService-Info.plist`.
- `CRM_API_BASE_URL` *(optional)*: Your live **Silver Ray CRM - React** URL (defaults to `https://silverray.com.au/crm`).
- Brevo SMTP / API credentials (`xsmtpsib-...` or `xkeysib-...`) are stored securely in Firebase (`crmSecrets/brevo`) from the app's **Email SMTP** tab rather than baked into the IPA.

## 4. Build & Publish to TestFlight / App Store Connect
1. In Codemagic, select workflow **`Silver Ray Realty iOS -> App Store Connect`** (`silverray-ios-appstore`) and click **Start new build**.
2. Codemagic will automatically run `xcodegen generate`, fetch your Apple distribution certificates & provisioning profiles, increment the build number above the latest TestFlight build for Apple ID `6838765459`, build the signed `.ipa`, and upload it directly to **App Store Connect -> TestFlight**.
3. Once verified in TestFlight, submit for App Review inside App Store Connect.
