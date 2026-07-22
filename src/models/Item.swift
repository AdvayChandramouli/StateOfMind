//
//  Item.swift
//  StateOfMind
//
//  Created by Advay Chandramouli on 7/22/26.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
