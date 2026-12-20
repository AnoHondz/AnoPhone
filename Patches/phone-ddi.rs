mod phone_ddi {
    use super::*;
    use idevice::cryptexd::{self, Cryptex1Assets};
    use sha2::{Digest, Sha256};
    use std::sync::Mutex;

    // One foreground setup attempt for one authenticated phone. Ordinary
    // connects, discovery and background reconnects never grant permission.
    static REQUEST: Mutex<Option<String>> = Mutex::new(None);

    #[unsafe(no_mangle)]
    pub unsafe extern "C" fn skyphone_prepare_ddi(device: *const std::ffi::c_char) {
        let id = if device.is_null() {
            None
        } else {
            // SAFETY: PhoneSetup supplies a borrowed NUL-terminated Swift string.
            unsafe { std::ffi::CStr::from_ptr(device) }
                .to_str()
                .ok()
                .map(str::to_owned)
        };
        if let Ok(mut request) = REQUEST.lock() {
            *request = id;
        }
    }

    pub(super) fn pending(id: &str) -> bool {
        REQUEST.lock().is_ok_and(|slot| slot.as_deref() == Some(id))
    }

    pub(super) fn take(id: &str) -> bool {
        REQUEST
            .lock()
            .is_ok_and(|mut slot| slot.take().as_deref() == Some(id))
    }

    const ROOT: &str = "https://raw.githubusercontent.com/doronz88/DeveloperDiskImage/69c05aa371c3b85178bd293eea030a4bfb40b847/PersonalizedImages/Xcode_iOS_DDI_Cryptex";
    // Xcode 27C47. Never use an unpinned branch, executable mirror response
    // or server-provided path. No phone identifiers go to the mirror.
    const FILES: [(&str, usize, &str); 5] = [
        (
            "BuildManifest.plist",
            804097,
            "82dfaea6380c3c4e4c9f2d367b0f8524d3ccf3669ad5ce7d4a4f84b9daed61cb",
        ),
        (
            "Image.dmg.trustcache",
            1983,
            "d679b8aba65c3b38a0effb50c6e64865bcf83501bf614e212bd1343731b540ba",
        ),
        (
            "Image.dmg.cryptex_info",
            428,
            "d4cc2a0ac05e7df055e508a121188f046e0c811fb51df3196b47fa6d27631dfc",
        ),
        (
            "Image.dmg.root_hash",
            229,
            "757685da3dbc0d572682359ae9fb6ddcc53bf46f9af178359d55a03c6d40f500",
        ),
        (
            "Image.dmg",
            19717632,
            "e4b0de4bdf85edaacd01da60813e19aace08c727acb4ceb0e5309c7a3d2d8cea",
        ),
    ];

    fn valid(bytes: &[u8], file: (&str, usize, &str)) -> bool {
        bytes.len() == file.1 && format!("{:x}", Sha256::digest(bytes)) == file.2
    }

    async fn fetch(index: usize) -> Result<Vec<u8>, PublicFailure> {
        let file = FILES[index];
        let response = idevice::http::HttpRequest::get(format!("{ROOT}/{}", file.0))
            .https_only()
            .send()
            .await
            .map_err(|_| developer_image_unavailable())?;
        if response.status != 200 || !valid(&response.body, file) {
            return Err(developer_image_unavailable());
        }
        Ok(response.body)
    }

    async fn assets() -> Result<Cryptex1Assets, PublicFailure> {
        let manifest: plist::Dictionary =
            plist::from_bytes(&fetch(0).await?).map_err(|_| developer_image_incompatible())?;
        let identity = idevice::tss::select_cryptex_build_identity(&manifest)
            .map_err(|_| developer_image_incompatible())?;
        let trust = fetch(1).await?;
        let info = fetch(2).await?;
        let hash = fetch(3).await?;
        Ok(Cryptex1Assets::from_parts(
            fetch(4).await?,
            trust,
            info,
            hash,
            identity.clone(),
        ))
    }

    async fn image_present(
        provider: &mut impl RsdProvider,
        handshake: &mut RsdHandshake,
    ) -> Result<bool, PublicFailure> {
        let installed = tokio::time::timeout(
            DEVELOPER_READINESS_TIMEOUT,
            cryptexd::installed_ddi(provider, handshake),
        )
        .await
        .map_err(|_| developer_image_connection_failed())?
        .map_err(|_| developer_image_connection_failed())?;
        Ok(installed.is_some())
    }

    pub(super) async fn prepare(
        provider: &mut impl RsdProvider,
        handshake: &mut RsdHandshake,
        authorized: bool,
    ) -> Result<DeveloperReady, PublicFailure> {
        let service = handshake
            .services
            .get("com.apple.security.cryptexd.remote")
            .ok_or_else(developer_image_incompatible)?;
        let supported = service.features.as_ref().is_some_and(|features| {
            [
                cryptexd::FEATURE_CRYPTEX_INSTALL,
                cryptexd::FEATURE_READ_IDENTIFIERS,
            ]
            .iter()
            .all(|key| features.iter().any(|v| v == key))
        });
        if image_present(provider, handshake).await? {
            return Ok(DeveloperReady);
        }
        if !supported {
            return Err(developer_image_incompatible());
        }
        if !authorized {
            return Err(developer_image_unavailable());
        }
        let bundle = assets().await?;
        // Xcode or another session may have installed it during the download.
        if image_present(provider, handshake).await? {
            return Ok(DeveloperReady);
        }
        // install_ddi obtains a fresh nonce, requests Apple's ticket and
        // re-queries the installed list. Never remove a pre-existing image.
        if let Err(error) = cryptexd::install_ddi(provider, handshake, &bundle).await {
            if !matches!(error, IdeviceError::Socket(_) | IdeviceError::ImageNotMounted) {
                return Err(developer_image_incompatible());
            }
            // A dropped transfer may have committed. Only retry once, in this
            // foreground request, after a separate successful absence check.
            tokio::time::sleep(Duration::from_secs(1)).await;
            let installed = tokio::time::timeout(
                Duration::from_secs(5),
                cryptexd::installed_ddi(provider, handshake),
            ).await.map_err(|_| developer_image_unavailable())?
                .map_err(|_| developer_image_unavailable())?;
            if installed.is_none() {
                cryptexd::install_ddi(provider, handshake, &bundle)
                    .await
                    .map_err(|_| developer_image_unavailable())?;
            }
        }
        Ok(DeveloperReady)
    }

    #[cfg(test)]
    mod tests {
        use super::*;
        #[test]
        fn missing_image_requires_an_unambiguous_inventory() {
            use plist::{Dictionary, Value};
            assert!(cryptexd::parse_inventory(None).is_err());
            let mut reply = Dictionary::new();
            assert!(cryptexd::parse_inventory(Some(&Value::Dictionary(reply.clone()))).is_err());
            let mut check = |entries| {
                reply.insert("remote-cryptex-array".into(), Value::Array(entries));
                cryptexd::parse_inventory(Some(&Value::Dictionary(reply.clone())))
            };
            assert!(check(vec![]).unwrap().is_empty());
            assert!(check(vec![Value::Dictionary(Dictionary::new())]).is_err());
            let mut entry = Dictionary::new();
            entry.insert("remote-cryptex-identifier".into(), Value::String(String::new()));
            assert!(check(vec![Value::Dictionary(entry.clone())]).is_err());
            entry.insert("remote-cryptex-identifier".into(), Value::String("com.apple.MobileAsset.DDI".into()));
            let image = Value::Dictionary(entry);
            assert!(check(vec![image.clone(), Value::Boolean(false)]).is_err());
            assert_eq!(check(vec![image]).unwrap()[0].identifier, "com.apple.MobileAsset.DDI");
        }

        #[test]
        fn transfer_uses_partial_window_before_waiting_for_credit() {
            use tokio::io::{AsyncReadExt, AsyncWriteExt};
            let rt = tokio::runtime::Builder::new_current_thread().enable_all().build().unwrap();
            rt.block_on(async {
                let (socket, mut peer) = tokio::io::duplex(8192);
                let mut client = idevice::RemoteXpcClient::new(socket).await.unwrap();
                let receiver = tokio::spawn(async move {
                    let mut magic = [0; 24];
                    peer.read_exact(&mut magic).await.unwrap();
                    let mut received = Vec::new();
                    let mut limit = 65535;
                    loop {
                        let mut header = [0; 9];
                        peer.read_exact(&mut header).await.unwrap();
                        let size = u32::from_be_bytes([0, header[0], header[1], header[2]]) as usize;
                        let mut bytes = vec![0; size];
                        peer.read_exact(&mut bytes).await.unwrap();
                        if header[3] != 0 { continue; }
                        assert!(size <= 16384);
                        received.extend(bytes);
                        assert!(received.len() <= limit);
                        if header[4] & 1 != 0 { return received; }
                        // Grant credit only after the previous window is consumed.
                        if received.len() == limit {
                            for stream in [0, 5] {
                                peer.write_all(&[0,0,4,8,0,0,0,0,stream,0,0,16,0]).await.unwrap();
                            }
                            limit += 4096;
                        }
                    }
                });
                let data = vec![0x5a; 100_000];
                tokio::time::timeout(Duration::from_secs(2), async {
                    client.send_file_transfer(1, &data).await.unwrap();
                    let received = receiver.await.unwrap();
                    assert_eq!(&received[24..], data.as_slice());
                }).await.expect("file transfer stalled waiting for full-size credit");
            });
        }
        #[test]
        fn consent_is_one_shot_and_device_scoped() {
            unsafe {
                skyphone_prepare_ddi(c"phone".as_ptr());
            }
            assert!(pending("phone"));
            assert!(!pending("other"));
            assert!(!take("other"));
            assert!(!take("phone"));
            unsafe {
                skyphone_prepare_ddi(c"phone".as_ptr());
            }
            assert!(take("phone"));
            assert!(!take("phone"));
        }
        #[test]
        fn rejects_corrupt_or_short_downloads() {
            let file = (
                "test",
                3,
                "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
            );
            assert!(valid(b"abc", file));
            assert!(!valid(b"abd", file));
            assert!(!valid(b"ab", file));
        }
        #[test]
        #[ignore = "downloads the pinned DDI, no device or personalization"]
        fn download_and_parse() {
            let rt = tokio::runtime::Builder::new_current_thread()
                .enable_all()
                .build()
                .unwrap();
            let bundle = rt.block_on(assets()).unwrap();
            bundle.nonce_domain().unwrap();
            bundle.cryptex1_properties().unwrap();
        }
    }
}
